defmodule Sluice.Ecto.JournalTest do
  use ExUnit.Case, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Sluice.Ecto.Journal
  @repo Application.compile_env!(:sluice_ecto, :test_repo)
  @opts [repo: @repo]
  @journal {Journal, @opts}

  setup do
    :ok = Sandbox.checkout(@repo)
    # Workflows and their actions run in their own processes.
    Sandbox.mode(@repo, {:shared, self()})
    start_supervised!(Sluice)
    :ok
  end

  describe "the journal" do
    test "stores and loads events in order, keeping any term" do
      events = [
        {:started, __MODULE__, %{"path" => "/x", nested: [1, {2, 3}]}, nil},
        {:action_started, :a, {String, :upcase, ["hi"]}},
        {:action_finished, :a, {:exception, {%RuntimeError{message: "boom"}, []}}},
        {:stopped, {:ok, :done}}
      ]

      for {event, seq} <- Enum.with_index(events),
          do: :ok = Journal.append(@opts, "w", seq, event)

      assert {:ok, loaded} = Journal.load(@opts, "w")
      assert loaded == Enum.with_index(events, fn event, seq -> {seq, event} end)
    end

    test "refuses a sequence number the workflow already has" do
      :ok = Journal.append(@opts, "w", 0, {:started, __MODULE__, nil, nil})
      assert {:error, :conflict} = Journal.append(@opts, "w", 0, {:stopped, :ok})
    end

    test "an unknown workflow has no events" do
      assert {:ok, []} = Journal.load(@opts, "nope")
    end

    test "lists workflows that started but haven't stopped, with their parents" do
      :ok = Journal.append(@opts, "done", 0, {:started, __MODULE__, nil, nil})
      :ok = Journal.append(@opts, "done", 1, {:stopped, :ok})
      :ok = Journal.append(@opts, "running", 0, {:started, __MODULE__, nil, nil})
      :ok = Journal.append(@opts, "child", 0, {:started, String, nil, "running"})

      assert {:ok, workflows} = Journal.incomplete(@opts)

      assert Enum.sort_by(workflows, & &1.id) == [
               %{id: "child", module: String, parent: "running"},
               %{id: "running", module: __MODULE__, parent: nil}
             ]
    end

    test "only takes string ids" do
      assert {:error, {:id_must_be_a_string, :atom_id}} =
               Journal.append(@opts, :atom_id, 0, {:stopped, :ok})
    end

    test "reports a database it can't use instead of raising" do
      defmodule NotStarted do
        use Ecto.Repo, otp_app: :sluice_ecto, adapter: Ecto.Adapters.Postgres
      end

      assert {:error, _} = Journal.append([repo: NotStarted], "w", 0, {:stopped, :ok})
      assert {:error, _} = Journal.load([repo: NotStarted], "w")
      assert {:error, _} = Journal.incomplete(repo: NotStarted)

      assert {:error, {:journal, _}} =
               Sluice.run(String, nil, journal: {Journal, repo: NotStarted})
    end
  end

  defmodule Steps do
    def step(test, name) do
      send(test, {:ran, name})
      name
    end

    def gate(test) do
      send(test, {:gate, self(), Sluice.action_id()})

      receive do
        :open -> :opened
      end
    end
  end

  defmodule ThreeSteps do
    @behaviour Sluice

    @impl Sluice
    def init(test), do: {:next, {:a, {Steps, :step, [test, :a]}}, %{test: test, done: []}}

    @impl Sluice
    def handle_output({:a, :a}, state),
      do: {:next, {:b, {Steps, :gate, [state.test]}}, %{state | done: [:a | state.done]}}

    def handle_output({:b, :opened}, state),
      do: {:next, {:c, {Steps, :step, [state.test, :c]}}, %{state | done: [:b | state.done]}}

    def handle_output({:c, :c}, state), do: {:stop, Enum.reverse([:c | state.done])}
  end

  defmodule Parent do
    @behaviour Sluice

    @impl Sluice
    def init(test), do: {:next, Sluice.sub(:child, ThreeSteps, test), nil}

    @impl Sluice
    def handle_output({:child, result}, _), do: {:stop, {:child, result}}
  end

  defp crash(id) do
    pid = Enum.find_value(Sluice.list(), &(&1.id == id && &1.pid))
    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}
  end

  describe "durable workflows" do
    test "a finished workflow's result is kept" do
      {:ok, "w"} =
        Sluice.start(ThreeSteps, self(), id: "w", journal: @journal, subscribe: :result)

      assert_receive {:gate, gate, _}
      send(gate, :open)
      assert {:ok, [:a, :b, :c]} = Sluice.await("w")

      assert {:ok, [:a, :b, :c]} = Sluice.run(ThreeSteps, self(), id: "w", journal: @journal)
      assert {:ok, events} = Journal.load(@opts, "w")
      assert length(events) == 8
    end

    test "a crashed workflow resumes from the database" do
      {:ok, "w"} = Sluice.start(ThreeSteps, self(), id: "w", journal: @journal)
      assert_receive {:ran, :a}
      assert_receive {:gate, _gate, gate_id}

      crash("w")

      assert {:ok, "w"} = Sluice.resume("w", journal: @journal, subscribe: :result)
      refute_received {:ran, :a}
      assert_receive {:gate, gate, ^gate_id}
      send(gate, :open)

      assert {:ok, [:a, :b, :c]} = Sluice.await("w")
    end

    test "resume_all brings back a tree of workflows" do
      {:ok, "p"} = Sluice.start(Parent, self(), id: "p", journal: @journal)
      assert_receive {:ran, :a}
      assert_receive {:gate, _, _}
      [%{pid: child_pid}] = Sluice.children("p")
      child_ref = Process.monitor(child_pid)

      crash("p")
      assert_receive {:DOWN, ^child_ref, :process, ^child_pid, _}

      assert [{"p", {:ok, "p"}}] = Sluice.resume_all(journal: @journal)
      :ok = Sluice.subscribe("p")

      assert_receive {:gate, gate, _}
      refute_received {:ran, :a}
      send(gate, :open)

      assert_receive {:sluice, "p", {:stopped, {:ok, {:child, {:ok, [:a, :b, :c]}}}}}
      assert {:ok, []} = Journal.incomplete(@opts)
    end
  end
end
