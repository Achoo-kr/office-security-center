# spec_check.exs — fast structural verification of syncept specs.
#
#   elixir scripts/spec_check.exs [--docs docs] [--impl lib/my_app/concepts]
#                                 [--state] [--strict]
#
#   --docs DIR    spec root (default: docs). Expects concepts/*.md, syncs/*.md
#   --impl DIR    also run drift + coupling checks against Elixir sources
#   --state       (re)generate docs/STATE.md from spec frontmatter (derived ledger)
#   --strict      promote warnings to errors
#
# Exit code 0 = all gates green. Nonzero = at least one error.
# Designed to run in well under a second: this is the syncept aliveness check
# for the spec corpus (saligo). Checks C1..C7 (concepts), S1..S4 (syncs),
# I1..I3 (implementation drift/coupling), G0 (phenomena gate).

Code.require_file("syncept_lib.exs", __DIR__)

defmodule SpecCheck do
  def main(argv) do
    opts = parse_args(argv, %{docs: "docs", impl: nil, state: false, strict: false})
    corpus = Syncept.load_corpus(opts.docs)

    issues =
      check_phenomena(opts.docs) ++
        Enum.flat_map(corpus.concepts, &check_concept(&1, corpus)) ++
        Enum.flat_map(corpus.syncs, &check_sync(&1, corpus)) ++
        if(opts.impl, do: Enum.flat_map(corpus.concepts, &check_impl(&1, corpus, opts.impl)), else: [])

    if opts.state, do: write_state(corpus, opts, issues)
    report(corpus, issues, opts)
  end

  # ---------------- concept checks ----------------

  defp check_concept(%{name: nil, path: p}, _), do: [err(p, "C0", "frontmatter missing `concept:` name")]

  defp check_concept(c, corpus) do
    pseudo? = c.kind == "pseudo"
    required = if pseudo?, do: ["Purpose", "Actions"], else: ["Purpose", "Principle", "State", "Actions"]

    missing_sections =
      for s <- required, not Map.has_key?(c.sections, s) do
        err(c.path, "C1", "missing section `## #{s}`")
      end

    bad_heads =
      for %{error: e} <- c.actions, do: err(c.path, "C1", e)

    actions = Enum.reject(c.actions, &Map.has_key?(&1, :error))

    known_types =
      c.type_params ++ Enum.map(c.sets, & &1.type) ++ Syncept.builtins()

    closure =
      Enum.flat_map(actions, fn a ->
        params = a.args ++ a.results ++ Enum.flat_map(c.sets, & &1.fields)
        bads = for {:bad, p} <- a.args ++ a.results, do: err(c.path, "C2", "unparseable param `#{p}` in #{a.name}")

        unknown =
          params
          |> Enum.filter(fn
            {:bad, _} -> false
            {_, t} -> t not in known_types
          end)
          |> Enum.map(fn {n, t} ->
            err(c.path, "C2", "#{a.name}: type `#{t}` (param `#{n}`) not in type_params, declared sets, or builtins")
          end)

        bads ++ unknown
      end)
      |> Enum.uniq()

    field_closure =
      c.sets
      |> Enum.flat_map(& &1.fields)
      |> Enum.filter(fn {_, t} -> t not in known_types end)
      |> Enum.map(fn {n, t} -> err(c.path, "C2", "state field `#{n}`: type `#{t}` unknown") end)
      |> Enum.uniq()

    others = for o <- corpus.concepts, o.name != nil, o.name != c.name, do: o.name

    standalone =
      others
      |> Enum.filter(&Regex.match?(~r/\b#{&1}\b/, c.body))
      |> Enum.map(fn o ->
        err(c.path, "C3", "mentions concept `#{o}` — concepts stand alone; coordination belongs in a sync (Beyond Objects §12)")
      end)

    principle_txt = Map.get(c.sections, "Principle", "")

    principle =
      if pseudo? or Enum.any?(actions, &String.contains?(principle_txt, &1.name)) do
        []
      else
        [warn(c.path, "C4", "Principle mentions no declared action — the principle should be an archetypal scenario exercising the actions")]
      end

    contracts =
      Enum.flat_map(actions, fn a ->
        cond do
          a.query? and a.returns == "" ->
            [err(c.path, "C5", "query #{a.name} has no `- returns:` line")]

          not a.query? and a.requires == "" and a.ensures == "" ->
            [err(c.path, "C5", "action #{a.name} has neither `- requires:` nor `- ensures:`")]

          true ->
            []
        end
      end)

    dups =
      actions
      |> Enum.frequencies_by(& &1.name)
      |> Enum.filter(fn {_, n} -> n > 1 end)
      |> Enum.map(fn {name, _} -> err(c.path, "C6", "duplicate action `#{name}`") end)

    status =
      if c.status in Syncept.statuses(),
        do: [],
        else: [err(c.path, "C7", "status `#{c.status}` not in #{inspect(Syncept.statuses())}")]

    missing_sections ++ bad_heads ++ closure ++ field_closure ++ standalone ++ principle ++ contracts ++ dups ++ status
  end

  # ---------------- sync checks ----------------

  defp check_sync(%{name: nil, path: p}, _), do: [err(p, "S0", "frontmatter missing `sync:` name")]

  defp check_sync(s, corpus) do
    registry = Map.new(for c <- corpus.concepts, c.name, do: {c.name, c})

    when_empty =
      if s.when == [], do: [err(s.path, "S1", "empty `## When` — a sync must fire on at least one action")], else: []

    then_empty =
      if s.then == [], do: [err(s.path, "S1", "empty `## Then` — a sync must cause at least one action")], else: []

    ref_checks =
      Enum.flat_map(
        Enum.map(s.when, &{&1, :when}) ++
          Enum.map(s.where, fn w -> {w.call, :where} end) ++
          Enum.map(s.then, &{&1, :then}),
        fn {call, clause} -> check_call(s, call, clause, registry) end
      )

    bound =
      Enum.flat_map(s.when, & &1.args) ++ Enum.flat_map(s.where, & &1.binds)

    binding_checks =
      Enum.flat_map(Enum.map(s.where, & &1.call) ++ s.then, fn call ->
        call.args
        |> Enum.filter(&Regex.match?(~r/^[a-z][a-z0-9_]*$/, &1))
        |> Enum.reject(&(&1 in bound))
        |> Enum.map(fn v ->
          err(s.path, "S3", "`#{v}` used in #{call.concept}.#{call.action} but bound by no When arg or Where clause")
        end)
      end)

    gate_checks =
      Enum.flat_map(Enum.uniq(Enum.map(s.when ++ s.then, & &1.concept)), fn cname ->
        case registry[cname] do
          nil -> []
          c -> gate(s, c)
        end
      end)

    when_empty ++ then_empty ++ ref_checks ++ binding_checks ++ gate_checks
  end

  defp check_call(s, call, clause, registry) do
    case registry[call.concept] do
      nil ->
        [err(s.path, "S1", "references unknown concept `#{call.concept}`")]

      c ->
        case Enum.find(c.actions, &(&1.name == call.action)) do
          nil ->
            [err(s.path, "S2", "`#{call.concept}.#{call.action}` not declared in #{c.path}")]

          a ->
            cond do
              clause == :where and not a.query? ->
                [err(s.path, "S2", "Where clause calls action `#{call.concept}.#{call.action}` — Where may only query (read-only)")]

              clause in [:when, :then] and a.query? ->
                [err(s.path, "S2", "#{clause} clause fires query `#{call.concept}.#{call.action}` — When/Then take actions, not queries")]

              true ->
                []
            end
        end
    end
  end

  @rank %{"draft" => 0, "checked" => 1, "implemented" => 2, "live" => 3}

  defp gate(s, c) do
    srank = Map.get(@rank, s.status, 0)
    crank = Map.get(@rank, c.status, 0)

    if srank >= 1 and crank < min(srank, 2) do
      [err(s.path, "S4", "gate: sync is `#{s.status}` but concept #{c.name} is `#{c.status}` — a sync may not outrun its endpoints (G2/G6)")]
    else
      []
    end
  end

  # ---------------- implementation checks ----------------

  defp check_impl(c, corpus, impl_dir) do
    if c.status in ["implemented", "live"] and c.kind != "pseudo" do
      file = Path.join(impl_dir, Syncept.snake(c.name) <> ".ex")

      if not File.exists?(file) do
        [err(c.path, "I1", "status `#{c.status}` but #{file} not found (gate G4)")]
      else
        src = File.read!(file)

        missing =
          c.actions
          |> Enum.reject(&Map.has_key?(&1, :error))
          |> Enum.reject(fn a -> String.contains?(src, "def #{Syncept.code_fun(a.name)}(") end)
          |> Enum.map(fn a ->
            err(file, "I2", "spec drift: `#{a.name}` declared in #{c.path} but `def #{Syncept.code_fun(a.name)}(` not found")
          end)

        others = for o <- corpus.concepts, o.name not in [nil, c.name], o.kind != "pseudo", do: o.name

        coupling =
          others
          |> Enum.filter(fn o ->
            Regex.match?(~r/\b#{o}\./, src) or Regex.match?(~r/alias\s+[\w.]*\b#{o}\b/, src)
          end)
          |> Enum.map(fn o ->
            err(file, "I3", "references concept #{o} — concepts never call each other; move coordination to the sync layer")
          end)

        missing ++ coupling
      end
    else
      []
    end
  end

  # ---------------- phenomena gate ----------------

  defp check_phenomena(docs) do
    if File.exists?(Path.join(docs, "phenomena.md")),
      do: [],
      else: [warn(Path.join(docs, "phenomena.md"), "G0", "no phenomena inventory — write phenomena.md before carving concepts (gate G0)")]
  end

  # ---------------- STATE.md (derived ledger) ----------------

  defp write_state(corpus, opts, issues) do
    err_files = issues |> Enum.filter(&(&1.level == :error)) |> Enum.map(& &1.path) |> MapSet.new()

    crow = fn c ->
      n = length(Enum.reject(c.actions, &Map.has_key?(&1, :error)))
      ok = if MapSet.member?(err_files, c.path), do: "errors", else: "ok"
      "| #{c.name} | #{c.status} | #{n} | #{Path.relative_to_cwd(c.path)} | #{ok} |"
    end

    srow = fn s ->
      chain =
        Enum.map_join(s.when, ", ", &"#{&1.concept}.#{&1.action}") <>
          " -> " <> Enum.map_join(s.then, ", ", &"#{&1.concept}.#{&1.action}")

      ok = if MapSet.member?(err_files, s.path), do: "errors", else: "ok"
      "| #{s.name} | #{s.status} | #{chain} | #{ok} |"
    end

    content = """
    # STATE — syncept derived ledger

    Generated by `spec_check.exs --state` on #{DateTime.utc_now() |> DateTime.to_iso8601()}.
    Do not edit: statuses live in each spec's frontmatter (single source of truth).

    ## Concepts

    | Concept | Status | Actions | Spec | Check |
    |---|---|---|---|---|
    #{Enum.map_join(corpus.concepts, "\n", crow)}

    ## Syncs

    | Sync | Status | Causal chain | Check |
    |---|---|---|---|
    #{Enum.map_join(corpus.syncs, "\n", srow)}
    """

    File.write!(Path.join(opts.docs, "STATE.md"), content)
    IO.puts("wrote #{Path.join(opts.docs, "STATE.md")}")
  end

  # ---------------- reporting ----------------

  defp err(path, code, msg), do: %{level: :error, path: path, code: code, msg: msg}
  defp warn(path, code, msg), do: %{level: :warning, path: path, code: code, msg: msg}

  defp report(corpus, issues, opts) do
    issues = if opts.strict, do: Enum.map(issues, &%{&1 | level: :error}), else: issues

    for c <- corpus.concepts, c.name do
      n = length(Enum.reject(c.actions, &Map.has_key?(&1, :error)))
      q = Enum.count(c.actions, &(Map.get(&1, :query?) == true))
      sets = Enum.map_join(c.sets, ", ", & &1.type)
      IO.puts("concept #{c.name} [#{Enum.join(c.type_params, ", ")}]  #{c.status}  (#{n - q} actions, #{q} queries, sets: #{sets})")
    end

    for s <- corpus.syncs, s.name do
      IO.puts("sync    #{s.name}  #{s.status}")
    end

    IO.puts("")

    for i <- Enum.sort_by(issues, &{&1.level != :error, &1.path, &1.code}) do
      tag = if i.level == :error, do: "ERROR", else: "warn "
      IO.puts("#{tag} [#{i.code}] #{Path.relative_to_cwd(i.path)}: #{i.msg}")
    end

    errors = Enum.count(issues, &(&1.level == :error))
    warns = Enum.count(issues, &(&1.level == :warning))

    IO.puts("")

    if errors == 0 do
      IO.puts("spec_check: ALIVE — #{length(corpus.concepts)} concepts, #{length(corpus.syncs)} syncs, 0 errors, #{warns} warnings")
      System.halt(0)
    else
      IO.puts("spec_check: BROKEN — #{errors} errors, #{warns} warnings")
      System.halt(1)
    end
  end

  defp parse_args([], opts), do: opts
  defp parse_args(["--docs", d | rest], opts), do: parse_args(rest, %{opts | docs: d})
  defp parse_args(["--impl", d | rest], opts), do: parse_args(rest, %{opts | impl: d})
  defp parse_args(["--state" | rest], opts), do: parse_args(rest, %{opts | state: true})
  defp parse_args(["--strict" | rest], opts), do: parse_args(rest, %{opts | strict: true})
  defp parse_args([x | rest], opts) do
    IO.puts("ignoring unknown arg #{x}")
    parse_args(rest, opts)
  end
end

SpecCheck.main(System.argv())
