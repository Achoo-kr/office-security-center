# selftest_e2e.exs — compile the sync engine template with warnings-as-errors,
# wire the paper's punish_no_show sync, and prove the cascade + provenance live.
# Invoked by selftest.sh; can also run standalone: elixir scripts/selftest_e2e.exs

defmodule Selftest.Concepts.Reserving do
  @moduledoc false
  def init_state, do: %{reservations: %{}}

  def reserve(state, %{user: user, slot: slot} = args) do
    clash = Enum.any?(state.reservations, fn {_, r} -> not r.canceled and r.slot == slot end)

    if clash do
      {:error, :slot_taken}
    else
      id = System.unique_integer([:positive, :monotonic])
      r = %{user: user, slot: slot, canceled: false, args: args}
      {:ok, put_in(state, [:reservations, id], r), %{reservation: id}}
    end
  end

  def no_show(state, %{reservation: id}) do
    case state.reservations[id] do
      %{canceled: false} -> {:ok, put_in(state, [:reservations, id, :canceled], true), %{}}
      _ -> {:error, :not_a_no_show}
    end
  end

  def user_of(state, %{reservation: id}) do
    case state.reservations[id] do
      nil -> :none
      r -> {:ok, %{user: r.user}}
    end
  end
end

defmodule Selftest.Concepts.Karma do
  @moduledoc false
  def init_state, do: %{records: %{}}

  def punish(state, %{user: user}) do
    {:ok, update_in(state, [:records, user], fn c -> (c || 0) + 1 end), %{}}
  end
end

template = Path.expand(Path.join([__DIR__, "..", "templates", "sync_engine.ex.template"]))

rules_code = """
  def rules do
    [
      %{
        name: :punish_no_show,
        when: {Selftest.Concepts.Reserving, :no_show},
        where: [{[:user], {Selftest.Concepts.Reserving, :user_of, [:reservation]}}],
        then: [{Selftest.Concepts.Karma, :punish, [:user]}]
      }
    ]
  end
"""

src =
  template
  |> File.read!()
  |> String.replace("APP", "Selftest")
  |> String.replace("  def rules do\n    []\n  end", rules_code)

if not String.contains?(src, ":punish_no_show") do
  IO.puts("   FAIL: could not inject rules into the template (template shape changed?)")
  System.halt(1)
end

tmp = Path.join(System.tmp_dir!(), "syncept_selftest_#{System.unique_integer([:positive])}")
File.mkdir_p!(tmp)
sync_file = Path.join(tmp, "sync.ex")
File.write!(sync_file, src)

{out, code} = System.cmd("elixirc", ["--warnings-as-errors", "-o", tmp, sync_file], stderr_to_stdout: true)

if code != 0 do
  IO.puts(out)
  IO.puts("   FAIL: instantiated template did not compile clean under --warnings-as-errors")
  System.halt(1)
end

true = Code.append_path(tmp)

alias Selftest.Concepts.Karma
alias Selftest.Concepts.Reserving
alias Selftest.Sync

bag = %{Reserving => Reserving.init_state(), Karma => Karma.init_state()}

# 1. direct action succeeds
{:ok, bag, [{:direct, Reserving, :reserve, :ok}]} =
  Sync.act(bag, Reserving, :reserve, %{user: :alice, slot: :s3})

[res_id] = Map.keys(bag[Reserving].reservations)

# 2. failed firing condition is skipped, not raised
{:ok, ^bag, [{:direct, Reserving, :reserve, {:skipped, :slot_taken}}]} =
  Sync.act(bag, Reserving, :reserve, %{user: :bob, slot: :s3})

# 3. no_show cascades through the sync into Karma.punish, with provenance
{:ok, bag, prov} = Sync.act(bag, Reserving, :no_show, %{reservation: res_id})

[{:direct, Reserving, :no_show, :ok}, {:punish_no_show, Karma, :punish, :ok}] = prov
1 = bag[Karma].records[:alice]

File.rm_rf(tmp)
IO.puts("   ok (cascade fired: no_show -> punish_no_show -> Karma.punish; provenance intact)")
