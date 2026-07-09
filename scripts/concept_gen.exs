# concept_gen.exs — generate an Elixir concept module + test skeleton from a checked spec.
#
#   elixir scripts/concept_gen.exs docs/concepts/reserving.md --app MyApp \
#          [--out lib/my_app/concepts] [--test test/my_app/concepts] [--force]
#
# Gate G3: refuses to generate unless the spec's status is checked or later
# (--force overrides; use only for spikes).
#
# Generated shape (functional core, imperative shell later):
#   - relational state: one map per declared set, keyed by individual id
#   - actions:  action(state, args) :: {:ok, state, bindings} | {:error, reason}
#   - queries:  query(state, args)  :: {:ok, bindings} | :none      (read-only)
#   - the module references no other concept (enforced by spec_check --impl, I3)
# The operational principle is emitted as test #1 in the test skeleton.

Code.require_file("syncept_lib.exs", __DIR__)

defmodule ConceptGen do
  def main(argv) do
    {path, opts} = parse_args(argv)
    c = Syncept.parse_concept(path)

    if c.name == nil, do: abort("#{path}: frontmatter missing `concept:` name")

    if c.status == "draft" and not opts.force do
      abort("gate G3: #{c.name} is still `draft` — run spec_check, fix issues, set status: checked first (or --force)")
    end

    if c.kind == "pseudo" do
      abort("#{c.name} is a pseudo-concept (Requesting layer) — implement it as your Phoenix controller/LiveView, not a concept module")
    end

    app = opts.app
    snake = Syncept.snake(c.name)
    out_dir = opts.out || Path.join(["lib", Syncept.snake(app), "concepts"])
    test_dir = opts.test || Path.join(["test", Syncept.snake(app), "concepts"])

    mod_path = Path.join(out_dir, snake <> ".ex")
    test_path = Path.join(test_dir, snake <> "_test.exs")

    for {p, content} <- [{mod_path, module_source(c, app)}, {test_path, test_source(c, app)}] do
      if File.exists?(p) and not opts.force do
        IO.puts("skip  #{p} (exists; --force to overwrite)")
      else
        File.mkdir_p!(Path.dirname(p))
        File.write!(p, content)
        IO.puts("wrote #{p}")
      end
    end
  end

  # ---------------- module ----------------

  defp module_source(c, app) do
    actions = c.actions |> Enum.reject(&Map.has_key?(&1, :error)) |> Enum.reject(& &1.query?)
    queries = c.actions |> Enum.reject(&Map.has_key?(&1, :error)) |> Enum.filter(& &1.query?)

    """
    defmodule #{app}.Concepts.#{c.name} do
      @moduledoc \"\"\"
      concept #{c.name} [#{Enum.join(c.type_params, ", ")}]

      Purpose: #{oneline(section(c, "Purpose"))}

      Principle:
      #{indent(String.trim(section(c, "Principle")), "  ")}

      Spec: #{c.path}
      syncept: code follows spec — to change behavior, change the spec first,
      re-run spec_check, then update this module (gate G5).
      This module must not reference any other concept (spec_check --impl, I3);
      coordination lives in the sync layer.
      \"\"\"

      @type id :: term
    #{state_types(c)}
      @doc "Empty relational state."
      def init_state do
        %{#{Enum.map_join(c.sets, ", ", fn s -> "#{plural(s.type)}: %{}" end)}}
      end
    #{Enum.map_join(actions, "\n", &action_source/1)}
    #{Enum.map_join(queries, "\n", &query_source/1)}
      # -- helpers ----------------------------------------------------------

      @doc "Fresh persistent identity for a newly created individual."
      def fresh_id, do: System.unique_integer([:positive, :monotonic])
    end
    """
  end

  defp state_types(c) do
    sets =
      Enum.map_join(c.sets, "\n", fn s ->
        fields = Enum.map_join(s.fields, ", ", fn {n, t} -> "#{n}: #{eltype(t, c)}" end)

        "  @type #{type_name(s.type)} :: %{#{fields}}\n" <>
          "  @type state_#{plural(s.type)} :: %{id => #{type_name(s.type)}}"
      end)

    keys = Enum.map_join(c.sets, ", ", fn s -> "#{plural(s.type)}: state_#{plural(s.type)}" end)
    sets <> "\n  @type state :: %{#{keys}}\n"
  end

  # Elixir built-in typespec names must not be redefined (1.20 warns; keep clear of all of them).
  @reserved_types ~w(any term atom map tuple list boolean integer float number pid port
    reference binary bitstring char charlist fun function identifier iodata iolist keyword
    module mfa node timeout byte arity struct record dynamic no_return none nonempty_list)

  defp type_name(type) do
    s = Syncept.snake(type)
    if s in @reserved_types, do: s <> "_t", else: s
  end

  defp eltype("Flag", _), do: "boolean"
  defp eltype("Bool", _), do: "boolean"
  defp eltype(t, _) when t in ["Number", "Int", "Integer"], do: "number"
  defp eltype("Float", _), do: "float"
  defp eltype(t, _) when t in ["String", "Text", "Token", "Url"], do: "String.t()"
  defp eltype(_, _), do: "id"

  defp action_source(a) do
    """
      @doc \"\"\"
      #{a.head}
      requires: #{blank(a.requires)}
      ensures: #{blank(a.ensures)}
      \"\"\"
      def #{a.name}(state, #{args_pattern(a)}) do
        # TODO(syncept): enforce each `requires` as a firing condition (return
        # {:error, reason} when it does not hold), then apply `ensures`.
        _ = {state#{args_use(a)}}
        {:error, {:not_implemented, :#{a.name}}}
      end
    """
  end

  defp query_source(a) do
    """
      @doc \"\"\"
      #{a.head}   (query — read-only)
      returns: #{blank(a.returns)}
      \"\"\"
      def #{Syncept.code_fun(a.name)}(state, #{args_pattern(a)}) do
        # TODO(syncept): read state, return {:ok, bindings} or :none. No writes.
        _ = {state#{args_use(a)}}
        :none
      end
    """
  end

  defp args_pattern(%{args: []}), do: "_args"

  defp args_pattern(a) do
    "%{" <> Enum.map_join(good_args(a), ", ", fn {n, _} -> "#{n}: #{n}" end) <> "}"
  end

  defp args_use(%{args: []}), do: ""
  defp args_use(a), do: ", " <> Enum.map_join(good_args(a), ", ", fn {n, _} -> n end)

  defp good_args(a), do: Enum.reject(a.args, &match?({:bad, _}, &1))

  # ---------------- test ----------------

  defp test_source(c, app) do
    actions = c.actions |> Enum.reject(&Map.has_key?(&1, :error)) |> Enum.reject(& &1.query?)

    action_tests =
      Enum.map_join(actions, "\n", fn a ->
        """
          describe "#{a.name}/2" do
            test "requires: #{escape(blank(a.requires))}" do
              flunk("TODO(syncept): violate the firing condition, expect {:error, _}")
            end

            test "ensures: #{escape(blank(a.ensures))}" do
              flunk("TODO(syncept): run the action, assert the ensured relationships hold")
            end
          end
        """
      end)

    """
    defmodule #{app}.Concepts.#{c.name}Test do
      use ExUnit.Case, async: true

      alias #{app}.Concepts.#{c.name}, as: C

      # syncept: the operational principle is the archetypal scenario — test #1.
      describe "operational principle" do
        @tag :principle
        test "principle of #{c.name} holds end to end" do
          # Principle:
          #{indent(String.trim(section(c, "Principle")), "      # ")}
          _state = C.init_state()
          flunk("TODO(syncept): encode the principle as an executable scenario")
        end
      end

    #{action_tests}
    end
    """
  end

  # ---------------- small utils ----------------

  defp section(c, name), do: Map.get(c.sections, name, "")
  defp oneline(s), do: s |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == "")) |> Enum.join(" ")
  defp indent(s, pad), do: s |> String.split("\n") |> Enum.map_join("\n", &(pad <> &1))
  defp blank(""), do: "(none stated)"
  defp blank(s), do: s
  defp escape(s), do: s |> String.replace("\"", "'") |> String.slice(0, 80)
  defp plural(type), do: Syncept.snake(type) <> "s"

  defp abort(msg) do
    IO.puts("concept_gen: #{msg}")
    System.halt(1)
  end

  defp parse_args(argv) do
    {flags, pos} = Enum.split_with(argv, &String.starts_with?(&1, "--"))
    path = List.first(pos) || abort("usage: elixir scripts/concept_gen.exs <spec.md> --app MyApp [--out DIR] [--test DIR] [--force]")

    opts =
      argv
      |> Enum.chunk_every(2, 1)
      |> Enum.reduce(%{app: nil, out: nil, test: nil, force: "--force" in flags}, fn
        ["--app", v], acc -> %{acc | app: v}
        ["--out", v], acc -> %{acc | out: v}
        ["--test", v], acc -> %{acc | test: v}
        _, acc -> acc
      end)

    if opts.app == nil, do: abort("--app ModuleName is required (e.g. --app MyApp)")
    {path, opts}
  end
end

ConceptGen.main(System.argv())
