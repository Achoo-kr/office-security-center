# syncept_lib.exs — shared parser for syncept concept/sync specs.
# No dependencies. Elixir 1.14 through 1.20 (executed on 1.14, 1.18.4, 1.20.2). Loaded via Code.require_file by
# spec_check.exs and concept_gen.exs. This file is the single source of
# truth for the spec notation (the "Language" of the harness).

defmodule Syncept do
  @builtins ~w(String Text Number Int Integer Float Bool Flag Time Date DateTime Id Token Url Json)
  @statuses ~w(draft checked implemented live)

  def builtins, do: @builtins
  def statuses, do: @statuses

  # ---------------- frontmatter ----------------

  def split_frontmatter(raw) do
    case String.split(raw, ~r/^---\s*$/m, parts: 3) do
      ["", fm, body] -> {parse_fm(fm), body}
      _ -> {%{}, raw}
    end
  end

  defp parse_fm(fm) do
    fm
    |> String.split("\n", trim: true)
    |> Enum.reduce(%{}, fn line, acc ->
      case String.split(line, ":", parts: 2) do
        [k, v] -> Map.put(acc, String.trim(k), parse_fm_value(String.trim(v)))
        _ -> acc
      end
    end)
  end

  defp parse_fm_value("[" <> rest) do
    rest
    |> String.trim_trailing("]")
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp parse_fm_value(v), do: v

  # ---------------- sections ----------------

  def sections(body) do
    body
    |> String.split(~r/^##\s+/m)
    |> Enum.drop(1)
    |> Map.new(fn chunk ->
      [head | rest] = String.split(chunk, "\n")
      {String.trim(head), Enum.join(rest, "\n")}
    end)
  end

  # ---------------- concept parsing ----------------

  def parse_concept(path) do
    raw = File.read!(path)
    {fm, body} = split_frontmatter(raw)
    secs = sections(body)

    sets = parse_state(Map.get(secs, "State", ""))
    actions = parse_action_blocks(Map.get(secs, "Actions", ""), false)
    queries = parse_action_blocks(Map.get(secs, "Queries", ""), true)

    %{
      path: path,
      name: Map.get(fm, "concept"),
      kind: Map.get(fm, "kind", "concept"),
      type_params: List.wrap(Map.get(fm, "type_params", [])),
      status: Map.get(fm, "status", "draft"),
      sections: secs,
      sets: sets,
      actions: actions ++ queries,
      body: body
    }
  end

  # "- a set of Reservations with" followed by field lines.
  # Field forms:  "  - a user User"   |   "  - a User" (implicit name)
  def parse_state(text) do
    lines = String.split(text, "\n")

    {sets, current} =
      Enum.reduce(lines, {[], nil}, fn line, {done, cur} ->
        case state_line(line) do
          {:set, type} -> {push(done, cur), %{type: type, fields: []}}
          {:field, fname, ftype} when cur != nil -> {done, %{cur | fields: cur.fields ++ [{fname, ftype}]}}
          _ -> {done, cur}
        end
      end)

    push(sets, current)
  end

  defp state_line(line) do
    cond do
      m = Regex.run(~r/^-\s+a set of ([A-Z][A-Za-z0-9]*?)s?\s+with\s*$/, String.trim_trailing(line)) ->
        {:set, Enum.at(m, 1)}

      m = Regex.run(~r/^\s+-\s+an?\s+([a-z][a-z0-9_]*)\s+([A-Z][A-Za-z0-9]*)\s*$/, line) ->
        {:field, Enum.at(m, 1), Enum.at(m, 2)}

      m = Regex.run(~r/^\s+-\s+an?\s+([A-Z][A-Za-z0-9]*)\s*$/, line) ->
        {:field, snake(Enum.at(m, 1)), Enum.at(m, 1)}

      true ->
        :other
    end
  end

  defp push(list, nil), do: list
  defp push(list, cur), do: list ++ [cur]

  # "### name (a: T, b: U) : (r: R)" blocks with "- requires:" / "- ensures:" / "- returns:" lines
  def parse_action_blocks(text, query_default) do
    text
    |> String.split(~r/^###\s+/m)
    |> Enum.drop(1)
    |> Enum.map(fn chunk ->
      [head | rest] = String.split(chunk, "\n")
      body = Enum.join(rest, "\n")

      case Regex.run(~r/^(_?)([a-z][a-z0-9_]*)\s*\(([^)]*)\)\s*(?::\s*\(([^)]*)\))?\s*$/, String.trim(head)) do
        [_, u, name, args] ->
          build_action(u, name, args, "", body, query_default, head)

        [_, u, name, args, results] ->
          build_action(u, name, args, results, body, query_default, head)

        nil ->
          %{error: "unparseable action heading: #{inspect(String.trim(head))}"}
      end
    end)
  end

  defp build_action(underscore, name, args, results, body, query_default, head) do
    %{
      name: underscore <> name,
      head: String.trim(head),
      query?: underscore == "_" or query_default,
      args: parse_params(args),
      results: parse_params(results),
      requires: tag_lines(body, "requires"),
      ensures: tag_lines(body, "ensures"),
      returns: tag_lines(body, "returns")
    }
  end

  def parse_params(""), do: []

  def parse_params(str) do
    str
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn p ->
      case Regex.run(~r/^([a-z][a-z0-9_]*)\s*:\s*([A-Z][A-Za-z0-9]*)$/, p) do
        [_, n, t] -> {n, t}
        nil -> {:bad, p}
      end
    end)
  end

  defp tag_lines(body, tag) do
    Regex.scan(~r/^-\s*#{tag}:\s*(.+)$/m, body)
    |> Enum.map(fn [_, t] -> String.trim(t) end)
    |> Enum.join("; ")
  end

  # ---------------- sync parsing ----------------

  def parse_sync(path) do
    raw = File.read!(path)
    {fm, body} = split_frontmatter(raw)
    secs = sections(body)

    %{
      path: path,
      name: Map.get(fm, "sync"),
      status: Map.get(fm, "status", "draft"),
      when: parse_calls(Map.get(secs, "When", "")),
      where: parse_where(Map.get(secs, "Where", "")),
      then: parse_calls(Map.get(secs, "Then", "")),
      body: body
    }
  end

  def parse_calls(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
    |> Enum.map(&parse_call/1)
    |> Enum.reject(&is_nil/1)
  end

  def parse_call(line) do
    line = String.trim_leading(line, "- ") |> String.trim()

    case Regex.run(~r/^([A-Z][A-Za-z0-9]*)\.(_?[a-z][a-z0-9_]*)\s*(?:\(([^)]*)\))?/, line) do
      [_, c, a] -> %{concept: c, action: a, args: []}
      [_, c, a, args] -> %{concept: c, action: a, args: split_args(args)}
      nil -> nil
    end
  end

  defp split_args(str) do
    str |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
  end

  # where lines: "- x := Concept._q (args)"  |  "- x, y := Concept._q (args)"  |  "- Concept._pred (args)"
  def parse_where(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
    |> Enum.map(fn line ->
      line = String.trim_leading(line, "- ") |> String.trim()

      case Regex.run(~r/^([a-z][a-z0-9_,\s]*?)\s*:=\s*(.+)$/, line) do
        [_, binds, rhs] ->
          %{binds: binds |> String.split(",") |> Enum.map(&String.trim/1), call: parse_call(rhs)}

        nil ->
          %{binds: [], call: parse_call(line)}
      end
    end)
    |> Enum.reject(&is_nil(&1.call))
  end

  # ---------------- naming ----------------

  def snake(name) do
    name
    |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1_\\2")
    |> String.downcase()
  end

  def code_fun(action_name), do: String.trim_leading(action_name, "_")

  # ---------------- corpus loading ----------------

  def load_corpus(docs_dir) do
    concepts =
      Path.wildcard(Path.join([docs_dir, "concepts", "*.md"]))
      |> Enum.reject(&String.starts_with?(Path.basename(&1), "_"))
      |> Enum.map(&parse_concept/1)

    syncs =
      Path.wildcard(Path.join([docs_dir, "syncs", "*.md"]))
      |> Enum.reject(&String.starts_with?(Path.basename(&1), "_"))
      |> Enum.map(&parse_sync/1)

    %{concepts: concepts, syncs: syncs, docs: docs_dir}
  end
end
