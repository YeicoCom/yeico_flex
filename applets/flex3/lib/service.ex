defmodule Flex.Service do
  defmacro __using__(_) do
    quote do
      alias Applet.Api
      alias Applet.Api.Mdb

      def new(opts \\ []) do
        specs()
        |> Flex.Config.initial()
        |> Flex.Config.merge(opts)
      end

      def set(config, opts) do
        Flex.Config.merge(config, opts)
      end

      # opts:
      #   loop -> rdms \\ 0, level
      #   service -> name, deps
      def run(config, opts \\ []) do
        {name, opts} = Keyword.pop(opts, :name)
        {deps, opts} = Keyword.pop(opts, :deps)
        tag = "#{inspect(__MODULE__)}/#{name}"
        opts = Keyword.put_new(opts, :tag, tag)
        config = Flex.Config.compile(__MODULE__, specs(), config)

        setup = fn config ->
          par = Process.get(:__par__)
          Process.put(:__name__, name)
          Process.put(:__sid__, tag)
          Api.await(fn -> [] == Mdb.lookup({:clean, par}) end)
          if length(deps || []) > 0, do: Api.await(fn -> wait(deps) end)
          setup(config)
        end

        Api.loop(setup, config, opts)
      end

      defp wait(deps) do
        self = self()
        sid = Process.get(:__sid__)
        pids = for name <- deps, do: Mdb.lookup({:service, name})

        if Enum.all?(pids, fn list -> length(list) > 0 end) do
          pids = List.flatten(pids)

          Api.async(
            fn ->
              for {pid, _} <- pids, do: Process.monitor(pid)
              Api.receive()
              Api.kill(self)
            end,
            tag: "#{sid}:deps"
          )

          true
        end
      end

      defp ready() do
        par = Process.get(:__par__)
        name = Process.get(:__name__)
        stamp = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:millisecond)
        Mdb.register!({:service, name}, par: par, stamp: stamp)
        Mdb.register!(:service, name: name, par: par, stamp: stamp)
      end

      defp clean(clean, now? \\ false) do
        if now?, do: Api.safe(clean)
        name = Process.get(:__name__)
        par = Process.get(:__par__)
        setup = self()

        before = fn ->
          stamp = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:millisecond)
          Mdb.register!({:clean, par}, name: name, stamp: stamp)
          send(setup, :before)
        end

        task = Api.defer(clean, before: before)
        :ok = Api.receive(:before)
        task
      end
    end
  end

  alias Applet.Api
  alias Applet.Api.Mdb

  # stop by returned task
  def stop(%{pid: par}) when is_pid(par) do
    Api.kill(par)
    Api.await(fn -> [] == Mdb.lookup({:clean, par}) end)
  end

  # stop by service name (passed to run call)
  # for testing only: ignored while service restarting
  def stop(name) do
    for {_pid, opts} <- Mdb.lookup({:service, name}) do
      par = Keyword.get(opts, :par)
      Api.kill(par)
      Api.await(fn -> [] == Mdb.lookup({:clean, par}) end)
    end
  end

  # respawn by service name
  # for testing only: ignored while service restarting
  def kill(name) do
    for {pid, _} <- Mdb.lookup({:service, name}) do
      Api.kill(pid)
    end
  end

  # generic request/response interface
  def call(name, cmd, toms \\ 5_000) when is_integer(toms) and toms > 0 do
    case Mdb.lookup({:service, name}) do
      [] ->
        {:error, "Service not found"}

      [{pid, _}] ->
        caller = self()

        slave =
          spawn(fn ->
            id = UUID.uuid1()
            ref = Process.monitor(pid)
            send(pid, {:req, self(), id, cmd})

            receive do
              {:res, ^id, res} -> send(caller, {self(), res})
              {:DOWN, ^ref, _, ^pid, _} -> send(caller, {self(), {:error, "Service down"}})
              unexpected -> send(caller, {self(), {:error, unexpected: unexpected}})
            after
              toms -> send(caller, {self(), {:error, timeout: toms}})
            end
          end)

        receive do
          {^slave, res} -> res
        end

      _ ->
        {:error, "Multiple services found"}
    end
  end
end
