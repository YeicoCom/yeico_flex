# Flex3

Map for agents. Read it before editing this repo or an applet that vendors this library.

Flex 3 is an Elixir library plus a browser bundle that applets call. It compiles into the same node as the applet. It is a set of modules (`Flex.*`, `Modbus.*`) and scripts under `applets/flex3/`, plus the CSS/JS those screens assign. It is not a Mix application and not its own OTP app.

The library a consumer calls is `flex3.sh`, `applets/static/flex3.css`, `applets/static/flex3.js`, and the modules and scripts inside `applets/flex3/`. `applets/flex3.exs` is not part of that call. It is an example applet: it loads the beams, runs `applets/flex3/**/test/*.exs`, and starts the tryouts under `applets/flex3/tryout/`. A consumer reads it, and those tryouts, to see call shapes. A consumer does not `Api.evalf` it and does not take its body as the integration. The consumer calls only the pieces it needs from `applets/flex3/` (`code.exs`, a `Flex.*` module, a `Modbus.*` module, a backend, the CSS/JS).

Ignore version 1 and version 2. Leave them unread and unedited:

| Ignore | What it is |
| --- | --- |
| `applets/flex/`, `applets/flex.exs`, `flex.md` | Version 1 |
| `applets/flex2/`, `applets/flex2.exs`, `flex2.md` | Version 2 |
| `applets/app/`, `app.md`, `modbus.md`, `terminal.md`, `r307.md`, `fixme.md`, `readme.md`, `flex3.md` | Notes and experiments. The contract is this file and the flex3 tree |

Runtime the library sits on, documented elsewhere:

| Runtime | File | What an applet already has |
| --- | --- | --- |
| Basic | `~/yeico_applet/INCLUDE.md` | `Applet.Api`: `Api`, `Log`, `Bus`, `Adb`, `Udb`, `Mdb`, `Tcp`, `Udp`, `Net`, `Ip4`, `Dets` |
| Extended | `~/yeico_terminal/INCLUDE.md` | `use Terminal` / `use Terminal.Live`, `Terminal.view/3`, assets, `make.exs`, `# deps:`, `terminal dev` / `run` / `install` |

A production consumer is `~/yeico_checador` (`device.exs` on the Nerves device, `cloud.exs` on the VPS). The terminal template `flexy` vendors the same way.

## How a project vendors it

`flex3.sh` is the include step. A consumer project runs it from its own root (the directory that contains `applets/`). The script clones this repo into `deps/yeico_flex`, checks out a commit, and rsyncs `applets/flex3/` into the consumer's `applets/flex3/`. It also copies `flex3.sh` into the consumer.

```bash
# first time, from the consumer root
curl -sSL https://raw.githubusercontent.com/YeicoCom/yeico_flex/refs/heads/main/flex3.sh | sh

./flex3.sh install   # checkout the commit recorded in .flex3/commit, or main if that file is missing
./flex3.sh update    # checkout origin/main and write the new HEAD to .flex3/commit
```

`install` and `update` both `git clean -fdx` the clone before the rsync, so ignored files in this repo (`node_modules`, `_build`, `tryout/enabled`) do not travel. The rsync is `--delete`: files removed here disappear from the consumer's `applets/flex3/` on the next install.

The consumer keeps:

| Path | Role |
| --- | --- |
| `flex3.sh` | The copy of this script |
| `.flex3/commit` | The vendored git SHA. Commit this |
| `deps/` | Clone of this repo. Gitignore it |
| `applets/flex3/` | The rsync result. This is what the applet loads |
| `.flex3/twscan/` | Symlinks to the consumer's own applet dirs so their classes enter `flex3.css` |

`applets/flex3/tailwind.config.js` scans `../../.flex3/twscan/**/*.{ex,exs,js}` in addition to the flex3 tree. A consumer screen that uses `flex3.css` and its own HEEx classes links that applet directory there. The flexy template does `ln -s ../../applets/flexy .flex3/twscan/`. Without the link, Tailwind drops classes that appear only in the consumer.

Edit the library in this repo. Then run `./flex3.sh update` in the consumer. Editing `applets/flex3/` inside the consumer is overwritten by the next install.

## How an applet loads it

A consumer selects modules and scripts from `applets/flex3/`. It does not run `applets/flex3.exs`.

`make.exs` compiles every `applets/flex3/**/*.ex` into `applets/flex3/_build`. The consumer puts those beams on the code path with `code.exs`, then calls the modules it wants. Checador's device applet loads the beams, exports one serial port, and runs its own services. Its cloud applet loads the beams, starts two `Flex.BackendExs` nodes, and registers `Flex.Login`. Neither one evaluates `flex3.exs`.

```elixir
# deps: flex3.exs
use Terminal

Api.evalf("flex3/code.exs")

Flex.SerialExport.new()
|> Flex.SerialExport.set(tty: "/dev/ttyAMA2")
|> Flex.SerialExport.set(bauds: 57600)
|> Flex.SerialExport.set(port: 4041)
|> Flex.SerialExport.run(rdms: 1_000, name: "sensor_tty")
```

The `# deps: flex3.exs` line is the CLI build order. `make.exs` and the flex3 assets are built before the consumer applet. The CLI also `start!`s every route named there, so `flex3.exs` comes up as its own applet beside the consumer. That start is the example running. It is not the consumer importing the tryouts. The consumer body never calls `Api.evalf("flex3.exs")`.

`applets/flex3/code.exs` appends `_build` to the code path and purges every module whose beam was loaded from that directory. The next call loads the beam `make.exs` just wrote. Consumers call `code.exs` from their own body so a reload picks up a rebuilt `_build`.

`applets/flex3.exs`, when something starts it (`terminal dev flex3.exs`, or the CLI because of `# deps:`), does this:

1. `Adb.reset/0`.
2. Evaluates `flex3/code.exs`.
3. Evaluates every `applets/flex3/**/test/*.exs`.
4. `Adb.reset/0` again.
5. Evaluates a tryout when `applets/flex3/tryout/enabled/<name>.exs` exists and `applets/flex3/tryout/<name>.exs` exists. `tryout/enabled/` is gitignored and stripped by `git clean -fdx`, so a vendored copy runs no tryouts. A local checkout of this repo can.

Those steps belong to the example applet. A consumer that lists `flex3.exs` in `# deps:` gets them as a side effect of the CLI start, including `Adb.reset/0` on the shared map. The consumer writes its own `Adb` state in its own script, after that start. A failing test fails the example applet. The consumer's script is a separate `start!`.

`terminal dev flex3.exs` in this repo is how the examples run. Tryouts under `applets/flex3/tryout/` (`logic.exs`, `hmi.exs`, `widgets.exs`, `device.exs`, `serials.exs`, `mail.exs`, `vapid.exs`) show one module each. Copy the call you need into the consumer. Leave the rest.

Assets, built by the CLI from `applets/flex3/package.json`, `css/applet.css`, and `js/applet.js`:

| Built file | URL a view assigns |
| --- | --- |
| `applets/static/flex3.css` | `/applets/flex3.css` |
| `applets/static/flex3.js` | `/applets/flex3.js` |

DaisyUI classes are prefixed `daisy-` (`daisy-btn`, `daisy-modal`). Heroicons are `hero-<name>`, `hero-<name>-solid`, `hero-<name>-mini`, `hero-<name>-micro`. The JS bundle starts a LiveSocket on `/live` and registers hooks `Copy`, `Focus`, `Form`, `Gauth`, `History`, `Keypad`, `Reboot`, `Resize`, `Scroll`, `Spark`, `Theme`, `Vapid`. `Reboot` reloads the page from `reconnected`, so a dropped socket loads a fresh document instead of rejoining the old LiveView. The socket params include `width`, `height`, `tzoffset`, `tzname`, `locale`, `href`. `LiveScreen` copies `tzoffset` into shared state. The topbar color is the `barco` field of `applet_args`, default `#84cc16`.

`Flex.build/0` is the directory of the `Flex` beam (`applets/flex3/_build`). Backend nodes are started with `-pa` that directory so they can `use Flex.Backend`. `Flex.dir(:entry)` is `Api.path/1` of the entry route's basename.

## Rules

1. A consumer calls selected code under `applets/flex3/`. `applets/flex3.exs` and `applets/flex3/tryout/` are examples of those calls. Do not `Api.evalf("flex3.exs")` from a consumer, and do not treat the tryouts as a bundle that has to come along.
2. Call `Flex.*` and `Modbus.*` from an applet that already did `use Terminal` or `use Terminal.Live`. The modules are compiled against that runtime (`make.exs` needs the terminal beams loaded).
3. `use Flex.Service` and `use Flex.Reactor` belong in a compiled module (`defmodule` in a `.ex` file that `make.exs` compiles), because they call `defp specs/0`, `defp setup/1`, `defp inputs/1`, and `defp handler/1` defined in that module. A script-level `fn` passed into `Flex.ReactorWrapper` or `Flex.ReactiveLogic.add/3` is the other way to supply a handler.
4. Modules are global on the node. `Applet.start/0` sets `ignore_module_conflict: true`. A consumer module uses its own name (`Device.Sensor`), not `Flex.*`.
5. `Flex.Service` registers in `Mdb` under `{:service, name}` and `{:clean, par}`. `name` is the `:name` option of `run/2`. Two running services with the same name make `Flex.Service.call/3` return `{:error, "Multiple services found"}`.
6. `Api.loop` restarts `setup/1` when it returns or when that process dies. A service that should stay up loops on `receive`, or blocks. `Flex.LiveScreen` and `Flex.ReactiveLogic` block on `Api.receive/0` and then `exit(:kill)`, which makes the loop start `setup/1` again.
7. `ready/0` is how a dependency becomes visible. `run/2` with `deps: ["other"]` polls `Mdb` until `{:service, "other"}` exists, then monitors those pids and kills itself when one dies. Call `ready/0` only after the service can accept work. `Flex.SerialExport` calls it when socat logs `listening on`. `Flex.ModbusDevice` does not call it.
8. `clean/2` arms an `Api.defer` that runs when the setup process dies. `Flex.Service.stop/1` waits until the `{:clean, par}` entry is gone, so a defer that does not return makes `stop/1` wait out the applet's ~60 s limit. Pass `true` as the second argument to also run the cleanup at arm time.
9. Point values and service status live in `Adb` and move through `Api.putcast!/2`. A reactor or widget input `{:point, key}` subscribes with `Api.subget!/2`. Keys are plain strings. Prefix them with the applet (`"sensor:status"`) when they must stay private. Flex's own keys are below.
10. A backend is another Erlang node. Code in `backends/*.exs` and in a consumer's `backends/*.exs` runs there. It `use Flex.Backend` and calls `Api` / `Log` from that module. Those are `Flex.Backend.Api` and `Flex.Backend.Log`, reached by RPC back to the applet node. `Adb`, `Tcp`, and `Terminal.view` in the backend file are the backend node's own modules only if that node loaded them. `Api.putcast!/2` and `Api.call/4` always hit the applet node.
11. Secrets stay in `applets/secret/` (`gauth.json`, `mail.pass`, `mail.exs`, `vapid.json`). That directory is a symlink to `~/.secret` in the projects that have it. Do not copy it and do not commit it.
12. Leave `node_modules/`, `_build/`, `applets/static/flex3.css`, and `applets/static/flex3.js` to the CLI. `make.exs` deletes `_build` on every compile.

## Config and checks

`Flex.Config` turns a spec map into the config map `run/2` and `build/1` receive.

```elixir
defp specs(),
  do: %{
    driver: %{initial: nil, check: :binary},
    port: %{initial: 0, check: {:integer, 0, 65_535}}
  }
```

`new/1` fills `initial` and merges the keyword. `set/2` merges again. `run/2` and `Reactor.build/1` call `Flex.Config.compile/3`, which checks every key. A missing spec entry throws. A failed check throws `%{path: path, error: error, value: value}` from `Flex.Check.abort/3`. `path` looks like `"Elixir.Device.Sensor.driver"`.

`Flex.Check.check/3` specs:

| Spec | Accepts |
| --- | --- |
| `:any` | any term except `nil` |
| `:any?` | any term, including `nil` |
| `:integer`, `:float`, `:number`, `:binary`, `:boolean`, `:atom`, `:map`, `:list`, `:tuple` | that type. `:atom` rejects `nil` |
| the same with `?` | `nil` or that type |
| `{:integer, min, max}` | integer. `nil` bound means no bound. Same shape for `:float` and `:number` |
| `{:ge, n}`, `{:le, n}` | comparison |
| `{:in, list}` | membership |
| `{:list, n}` | list of length `n`. `{:list, nil, check}` checks each item. `{:list, n, check}` checks length and each item |
| `{:tuple, n}` and `{:tuple, n, check}` | same for tuples |
| `{:fun, n}`, `{:fun?, n}` | function of arity `n`. `?` allows `nil` |
| `{:starts_with?, prefix}` | binary with that prefix |
| `:ipv4`, `:ipv4?` | IPv4 string. `?` allows `nil` |
| `:source`, `:source?` | `{:const, term}`, `{:timer, ms}` with `ms` in `1..65535`, `{:shared, atom}`, `{:point, term}` |
| `:sink`, `:sink?` | `{:shared, atom}` or `{:point, term}` |
| `:input` | `{name, source}` with `name` an atom |
| a 2-arity function | called as `fun.(path, value)` and may `abort/3` |

## Services

`use Flex.Service` defines `new/1`, `set/2`, and `run/2`. The module supplies `specs/0` and `setup/1`.

```elixir
defmodule Device.Sensor do
  use Flex.Service
  use Terminal

  defp specs(), do: %{driver: %{initial: nil, check: :binary}}

  defp setup(%{driver: driver}) do
    ready()

    loop = fn loop ->
      receive do
        {:req, pid, id, "sync"} ->
          send(pid, {:res, id, :ok})
          loop.(loop)
      end
    end

    loop.(loop)
  end
end

Device.Sensor.new()
|> Device.Sensor.set(driver: "sensor_driver")
|> Device.Sensor.run(rdms: 1_000, name: "sensor_logic", deps: ["sensor_driver"])
```

`run/2` options:

| Key | Effect |
| --- | --- |
| `:name` | `Mdb` key `{:service, name}`. Required for `call/3`, `stop/1`, `kill/1`, and for anything that lists this service in `deps:` |
| `:deps` | list of names. The setup waits until each has a `{:service, name}` entry, then a tagged async kills this service when one of those pids dies |
| `:rdms`, `:level`, `:tag` | passed to `Api.loop/3`. Default tag is `"Elixir.TheModule/#{name}"` |

Inside `setup/1` the process dictionary holds `:__name__` (the `:name` option) and `:__sid__` (the tag). `:__par__` is the loop process, copied by the applet wrapper. The `use` also injects two private functions. `ready/0` registers `{pid, [par: par, stamp: stamp]}` at `{:service, name}`. `clean/1` and `clean/2` register an `Api.defer` under `{:clean, par}` and block the setup until that defer is armed. The cleanup runs when setup dies. `clean(fun, true)` also runs `fun` immediately.

Calls from outside, in `Flex.Service`:

| Function | Effect |
| --- | --- |
| `call(name, cmd, toms \\ 5_000)` | Finds the one `{:service, name}` pid, sends `{:req, caller, id, cmd}`, returns the `{:res, id, res}` payload. `{:error, "Service not found"}`, `{:error, "Multiple services found"}`, `{:error, "Service down"}`, `{:error, timeout: toms}` |
| `stop(name)` or `stop(%{pid: par})` | Kills the loop parent and waits until `{:clean, par}` is gone |
| `kill(name)` | Kills the current setup pid so `Api.loop` starts it again. Skips a service that has not called `ready/0` |

The request loop is the service's job. `call/3` does not know commands. Checador's `Device.Sensor` answers `"sync"`, `"enroll"`, and `"search"` this way.

Services shipped in the library:

| Module | What `setup/1` does |
| --- | --- |
| `Flex.ReactiveLogic` | One `Api.async` per reactor. Spec `shared` (map) and `reactors` (list). `add(config, mod, opts)` appends `{mod, mod.new(opts)}` |
| `Flex.LiveScreen` | `Terminal.view(path, handler, auth: auth)` for one fixed-size screen. `add(config, {x, y}, mod, opts)` appends a widget |
| `Flex.ModbusDevice` | Polls a master and reads/writes `Flex.Points` keys. See Modbus |
| `Flex.ModbusSlave` | TCP server that answers Modbus from an `Adb` image |
| `Flex.SerialExport` | `MuonTrap` runs `socat` from a tty to `ip:port`. Stdout and stderr are read in the setup process. `ready/0` runs when a line contains `listening on`. Cleanup kills the MuonTrap task |
| `Flex.ShellCommand` | `System.shell` of `run`, and of `kill` on cleanup. The script sees `FLEX_RUN` = `Terminal.dpath("@tmp/shell-command")`. A trailing `&` keeps `System.shell` blocked until the child is killed; `kill` is how the loop can restart |
| `Flex.EchoServer` | TCP echo. `ip` is `"127.0.0.1"` or `"0.0.0.0"`, `port` `0` lets the OS pick |
| `Flex.BackendExs` | Starts `elixir` on `name@localhost` with the script at `route`. Needs an `elixir` binary (dev and VPS) |
| `Flex.BackendApp` | Starts the Erlang VM on `name@localhost` and `application.ensure_all_started(app)`. Dev reads `applets/<name>/_build/dev`. Otherwise `applets/<name>.app`. This is the Nerves path |

`Flex.ShellCommand` spec: `run` binary, `kill` binary or `nil`, `e2o?` (default `true`, stderr joined to stdout), `o2l?` (default `false`, log the output).

`Flex.SerialExport` spec: `tty` binary, `bits` `"8n1"`, `bauds` one of `9600 | 57600 | 115200`, `ip` `"127.0.0.1"` or `"0.0.0.0"`, `port` `0..65535`. Checador exports `/dev/ttyAMA2` at 57600 to port 4041 and a later service connects to `127.0.0.1:4041`.

`Flex.EchoServer` and `Flex.ModbusSlave` accept on the setup process and `Tcp.owner/2` each client to an `Api.async` before reading. That is the applet socket rule.

## Reactors

`use Flex.Reactor` defines `new/1` and `build/1`. The module supplies `specs/0`, `inputs/1`, and `handler/1`. `build/1` returns `%{handler: fun, inputs: list}`.

`Flex.ReactorWrapper` is the reactor for a script `fn`:

```elixir
Flex.ReactiveLogic.new()
|> Flex.ReactiveLogic.add(Flex.ReactorWrapper,
  inputs: [
    {:const1, {:const, -1}},
    {:timer1, {:timer, 100}},
    {:point1, {:point, "logic1:point1"}}
  ],
  handler: fn %{state: state, inputs: inputs} ->
    Api.putcast!("logic1:calc1", (inputs.point1 || inputs.const1) * inputs.timer1)
    state
  end
)
|> Flex.ReactiveLogic.run(rdms: 1_000, name: "logic1")
```

Inputs are `{name, source}`. `Flex.ReactiveLogic.init/3` turns them into the `inputs` map:

| Source | Initial value | Later event |
| --- | --- | --- |
| `{:const, term}` | `term` | none |
| `{:timer, ms}` | `0`, then `send_after` | `{:timer, name}` and the integer increments |
| `{:point, key}` | `Api.subget!(key, sarg: {:point, index, name}, defv: nil)` | `{:point, name}` with the cast value |
| `{:shared, key}` | `shared[key]` from the service config | not updated inside `ReactiveLogic` |

The handler is called with `%{rid, state, index, event, inputs}` and returns the next `state`. `event` is `:mount` first. A raise, a throw, or an unexpected message is logged at `:warn` and that reactor async ends. The service process stays blocked on `Api.receive/0`.

On a `Flex.LiveScreen` the same reactor shape is a widget. `inputs/1` may also return `{:shared, key}`. The screen handler calls the widget with:

| `:event` | Handler returns |
| --- | --- |
| `:mount` | initial state |
| `:render` | a HEEx sigil (this return is rendered, not stored) |
| `{:timer, name}` | next state. `inputs[name]` has been incremented |
| `{:point, name}` | next state. `inputs[name]` is the new `Adb` value |
| `{:shared, name}` | next state. `inputs[name]` is the new shared value |
| `{:event, event, params}` | next state. `event` is the `phx-click` / `phx-change` name. `params` is the string map from the browser. Include `phx-value-index={@index}` so the screen can route the event |
| `{:close, modal, params}` | next state, after the modal closes |

The mount context also has:

| Key | Use |
| --- | --- |
| `:index` | integer position in the widget list. Pass it back as `phx-value-index` |
| `:pos` | `{x, y}` passed to `LiveScreen.add/4` |
| `:wid` | `"Elixir.Flex.LiveScreen/<name>:widget:<index>"` |
| `:push` | `push.(event, params)` sends a LiveView push event |
| `:share` | `share.(key, value)` writes shared state and wakes every widget that input `{:shared, key}` |
| `:modal` | `modal.(%{handler: fun, props: map})` opens `Flex.Modal`. `modal.(nil)` closes it. The screen adds `:index` |

`Flex.LiveScreen` spec:

| Key | Default | Check |
| --- | --- | --- |
| `path` | `nil` | binary, required before `run` |
| `title` | `nil` | binary |
| `width`, `height` | `nil` | integer `1..65535`. The panel is scaled to fit the browser |
| `theme` | `nil` | binary or `nil`. Daisy `data-theme` |
| `auth` | `nil` | map or `nil`, passed to `Terminal.view/3` |
| `pass` | `nil` | 0-arity function or `nil`. When set, render shows a password form until `pass.()` equals the submitted `"pass"` |
| `shared` | `%{}` | map. Mount also writes `:tzoffset`, `:connected?`, `:localhost?`, `:keypad?`, `:title`, `:width`, `:height`, `:class`, `:pass` when absent |
| `applet` | `"flex3"` | asset name: `/applets/<applet>.css` and `.js` |
| `suffix` | `" · Flex"` | `page_suffix` |
| `favicon`, `barco`, `style` | `nil` | optional binary. `barco` is the topbar color. `style` is raw CSS |
| `class` | `%{}` | map |
| `keypad` | `fn _ -> false end` | 1-arity, receives `localhost?`. `true` shows `Flex.Keypad` on the password form |
| `widgets` | `[]` | built with `add/4` |

The screen listens for `hook:resize` (the `Resize` hook) and scales the `width`×`height` panel into the window. Escape and the modal close button send `modal:close`.

## Widgets

`Flex.ValueWidget` is the form control. It is a reactor. Wire `render:` to one of `Flex.DaisyWidgets`.

```elixir
Flex.LiveScreen.new()
|> Flex.LiveScreen.set(path: "/")
|> Flex.LiveScreen.set(title: "HMI")
|> Flex.LiveScreen.set(width: 800)
|> Flex.LiveScreen.set(height: 480)
|> Flex.LiveScreen.add({10, 70}, Flex.ValueWidget,
  render: &Flex.DaisyWidgets.toggle/1,
  sink: {:shared, :toggle},
  class: "daisy-toggle-accent",
  ocast: fn v -> v == "on" end
)
|> Flex.LiveScreen.run(name: "hmi")
```

| Option | Meaning |
| --- | --- |
| `render` | 1-arity HEEx function. Called with the widget state on `:render` |
| `source` | where the displayed value comes from. Stored on state as `:ivalue` |
| `sink` | where a user edit is written. `{:shared, atom}` calls `share/2`. `{:point, key}` calls `Api.putcast!/2`. State flag `:sink?` is true when set |
| `visible` | source. `visible?` is a 1-arity function of that value. Default visible |
| `icast` | 1-arity, maps the input before it is shown |
| `ocast` | 1-arity, maps the browser value before it is stored and written. The browser sends strings (`"on"`, the option value) |
| `oinitial`, `oinitial?` | when `oinitial?` is true, mount writes `oinitial` through `ocast` into the sink |
| `class` | binary appended to the Daisy class |
| `props` | map passed through to the Daisy function (`text`, `options`, `min`, `max`, `step`, `size`, `type`) |

`Flex.DaisyWidgets` functions and the assigns they read: `label/1` (`ivalue`), `button/1` (`props.text`, click sends `ovalue`), `select/1` (`props.options` as `{value, label}`, `props.size` at least 2), `toggle/1`, `range/1` (`props.min`, `props.max`, `props.step`), `progress/1` (`props.max`, `props.type == :radial`, `props.size`, `props.thickness`), `theme/1` (radios `default`, `dark`, `light`). Edits come back as the event `"value:change"` with `params["ovalue"]`. A checkbox omits `ovalue` when unchecked.

`Flex.SparkWidget` keeps a list of numbers (default `maxlen` 25) and renders a `div` with `phx-hook="Spark"` and `phx-update="ignore"`. `source` is the next sample. `icast` maps it.

`Flex.MovingAnalogIndicator` draws a vertical bar. `value` and `visible` are sources. `bar` is `{width, height}` default `{40, 120}`. `range` is `{low, high}` default `{0.0, 10.0}`. `warn` and `error` are optional `{low, high}` bands. `cast` maps the number. `rounded?` and `border?` default false.

`Flex.Modal.render/1` is the dialog `LiveScreen` wraps around `modal.handler`. Assigns: `title`, `index`, `theme`, `close` and `away` default `"modal:close"`. `Flex.Keypad.render/1` is the on-screen digit pad. Assign `input` is the DOM id of the field the `Keypad` hook writes into.

`Flex.Parse.float/1` returns `{:ok, float}` or `{:error, string}`. It accepts `"1"`, `".5"`, and `"5."`. `float!/1` throws the error.

## Points

`Flex.Points` is the typed `Adb` layer Modbus uses.

| Function | Behavior |
| --- | --- |
| `get_key(dir, type, name)` | `"#{dir}:#{type}:#{name}"`. `dir` is `:source` or `:sink` |
| `get_value(key)` | `Adb.get`. Missing source/sink float is `0.0`. Any other missing key is `0` |
| `subget_value(key)` | same defaults, through `Api.subget!/1` |
| `put_value(key, val)` | checks the prefix, then `Api.putcast!/2`. Raises on a bad type or range |
| `get_limits(type)` | `:bit` `0..1`, `:status` `0..3`, `:uint16` `0..65535`, `:sint16` `-32768..32767`, `:float` unbounded |

Checked prefixes are `source:` and `sink:` plus `:bit:`, `:uint16:`, `:sint16:`, `:float:`, `:status:`. Any other key is stored as-is. `Flex.ModbusDevice` writes `source:status:<name>` (`1` starting, `2` started, `3` error) and `source:stamp:<name>` (a `NaiveDateTime`). The stamp key skips the range check.

`Modbus.Points.accessors/1` builds `%{get, put}` for each comma-separated name in a device point. Direction comes from the Modbus type:

| Point `type` | `Adb` dir | Value type |
| --- | --- | --- |
| `"RDI"`, `"RDO"` | `source` | `:bit` |
| `"WDO"` | `sink` | `:bit` |
| `"RRI"`, `"RRO"` | `source` | from `encoding` |
| `"WRO"` | `sink` | from `encoding` |

`encoding` `"NONE"` and the `U16*` encodings use `:uint16`. `S16*` uses `:sint16`. `F32*` uses `:float`. Names `"D0,D1"` on an `"RDI"` point are keys `source:bit:D0` and `source:bit:D1`.

## Modbus

`Flex.ModbusDevice` is the master poller. `Flex.ModbusSlave` is the TCP slave.

```elixir
Flex.ModbusDevice.new()
|> Flex.ModbusDevice.set(name: "device1")
|> Flex.ModbusDevice.set(ip: "127.0.0.1")
|> Flex.ModbusDevice.set(port: 4031)
|> Flex.ModbusDevice.set(proto: "TCP")
|> Flex.ModbusDevice.set(delay: 20)
|> Flex.ModbusDevice.add(%{
  type: "WDO",
  slave: 1,
  address: 0,
  encoding: "NONE",
  names: "D0,D1"
})
|> Flex.ModbusDevice.run(rdms: 1_000, name: "device1")

Flex.ModbusSlave.new()
|> Flex.ModbusSlave.set(key: "modbus:slave:tcp")
|> Flex.ModbusSlave.set(proto: "TCP")
|> Flex.ModbusSlave.set(ip: "127.0.0.1")
|> Flex.ModbusSlave.set(port: 4031)
|> Flex.ModbusSlave.run(name: "tcp:4031")
```

Device spec: `name` binary, `ip` binary default `"127.0.0.1"`, `port` `0..65535`, `proto` `"TCP"` or `"RTU"`, `delay` milliseconds between scans, `points` via `add/2`. Point fields: `type` one of `RDI RDO WDO RRI RRO WRO`, `slave` `0..255`, `address` `0..65535`, `encoding` one of `NONE U16BE U16LE S16BE S16LE F32BE F32LE`, `names` a non-empty comma-separated binary. `F32*` consumes two registers per name.

Each scan reads sources into `Flex.Points` and writes sinks from `Flex.Points`. A transport or spec error is logged at `:warn` and the status key goes to `3` on cleanup. `delay` is `Api.sleep/1` at the start of every scan.

Slave spec: `key` binary (the `Adb` image), `port`, `proto` `"TCP"` or `"RTU"`, `ip` `"127.0.0.1"` or `"0.0.0.0"`. The image is a map of `"#{slave}:d:#{address}"` and `"#{slave}:r:#{address}"` to integers. Coils and discrete inputs share `"d"`. Holding and input registers share `"r"`. Missing cells read as `0`.

Command tuples, also what `Modbus.Master.exec/3` takes:

| Tuple | PDU |
| --- | --- |
| `{:rc, slave, address, count}` | read coils |
| `{:ri, slave, address, count}` | read discrete inputs |
| `{:rhr, slave, address, count}` | read holding registers |
| `{:rir, slave, address, count}` | read input registers |
| `{:fc, slave, address, 0 \| 1}` or `{:fc, slave, address, [0 \| 1]}` | write coil or coils |
| `{:phr, slave, address, value}` or `{:phr, slave, address, [values]}` | write register or registers |

`Modbus.Master.open/1` options: `:ip`, `:port`, `:proto` (`Modbus.TcpProtocol` or `Modbus.RtuProtocol`), `:trans` (`Modbus.TcpTransport`). Returns `{:ok, conn}` or `{:error, reason}`. `exec/3` returns `{:ok, conn}`, `{:ok, conn, values}`, or `{:error, conn, error}`. Read timeout defaults to 4000 ms (`:timeout`). `:tracer` is `fn direction, binary -> ... end` with direction `:output` or `:input`. `close/1` closes the transport. The `conn` map from each `exec` is the one to pass next. `Modbus.Protocol.by_name/1` maps `"TCP"` and `"RTU"`.

`Modbus.Session.open/1` runs the master on an `Api.run` process. `exec(pid, cmd, opts)` accepts a command tuple or a text line. `close/1` stops it.

`Modbus.Command` text form, summarized by `Modbus.Help.short/0`:

```
s=Slave,a=Address,c=[rdi,rdo,wdo,rri,rro,wro],d=Data,e=[u16be,u16le,s16be,s16le,f32be,f32le]#Comment
```

Numbers are decimal unless prefixed `h` (hex) or `b` (binary). `d` is a count on reads, a bit list on `wdo`, or colon-separated register values on `wro`. `Modbus.Command.safe_parse/1` returns `{:ok, %{cmd: tuple, get: fun}}` or `{:error, error}`.

`Modbus.Convert.to/2` and `from/2` take `:u16be`, `:u16le`, `:s16be`, `:s16le`, `:f32be`, `:f32le`. Floats are two 16-bit words. `0xFFFF, 0xFFFF` converts to `nil`. `Modbus.Encoder.for/1` returns `%{factor, encode, decode, parse}` for a device encoding name (`"U16BE"`, not the atom).

`Modbus.Crc`, `Modbus.Request`, `Modbus.Response`, `Modbus.Parser`, `Modbus.Utils`, and the protocol modules are the framing implementation. A consumer uses `Modbus.Master` or the two Flex services.

## Backends

`Flex.BackendExs` and `Flex.BackendApp` start a node named `<name>@localhost` on the same cookie as the applet node. They wait until `epmd` on localhost shows that name (`:pong`) and stream its stdout to `Log.trace`. The applet node calls `Node.start/1` if it was not already distributed.

Environment the child sees:

| Variable | Value |
| --- | --- |
| `BACKEND_NAME` | the service name, or the route basename |
| `BACKEND_ROUTE` | the `route` spec |
| `BACKEND_ENTRY` | `Api.entry/0` of the applet |
| `BACKEND_NODE` | `Node.self/0` of the applet |
| `BACKEND_COOKIE` | the cookie |
| `BACKEND_APPLETS` | `Api.path/0` |
| `BACKEND_HOME`, `BACKEND_TMP`, `BACKEND_ROOT` | `Terminal.home/0`, `tmp/0`, `root/0` |
| `BACKEND_DEV`, `BACKEND_DEVICE` | `"true"` or `"false"` |
| `BACKEND_APP` | application name, `BackendApp` only |
| `ERL_AFLAGS` | `+fnu`, `BackendApp` only |
| plus `env:` | list of `{binary, binary}` |

`Flex.Backend.Api` on the child:

| Function | Effect |
| --- | --- |
| `var/1`, `var/2` | `System.get_env` / `put_env` |
| `name/0`, `route/0`, `entry/0`, `master/0`, `home/0`, `cookie/0`, `app/0` | the variables above |
| `path/0`, `path/1` | `BACKEND_APPLETS` |
| `dev?/0`, `device?/0` | the flags above. `cloud?/0` reads `TERMINAL_CLOUD` |
| `connect/0` | `Node.connect` to the applet node, retried until it returns true |
| `call(mod, fun, args)` | `:rpc.call` on the applet node |
| `putcast!(key, value)` | `Api.putcast!` on the applet node |
| `dpath/1`, `fpath/1` | `Terminal.dpath` / `Terminal.fpath` on the applet node |
| `defer/1`, `safe/1`, `kill/1`, `sleep/1`, `await/1`, `receive/0` | local process helpers, same shapes as `Applet.Api` |

`Flex.Backend.Log.trace/1` through `error/1` RPC `Applet.broadcast!/3` so the line shows up on the applet's log bus. The text is `"#{route} #{name}/#{pid} #{term}"`. Both `putcast!` and `Log` return the term, so they pipe.

A backend announces readiness by casting `"backend:#{Api.name()}"`:

```elixir
use Flex.Backend

Mix.install([{:jason, "~> 1.0"}], system_env: %{ID: "#{__ENV__.file}/#{Api.name()}"})

Api.putcast!("backend:#{Api.name()}", true)
Log.debug("ready")
Api.sleep()
```

`Mix.install` keys `system_env` by `ID` because two backends that install the same deps otherwise wait on one build directory. Checador's cloud applet starts `cloud/backends/store.exs` and `cloud/backends/drive.exs` with `Flex.BackendExs` and waits on `Adb` flags those backends set through `putcast!`.

`Flex.Mail.build/1` prepares a `BackendExs` config for `applets/flex3/backends/mail.exs`. Options `:name` (default `"mail"`), `:mpass` (default `secret/<name>.pass`), `:mconf` (default `secret/<name>.exs`). Returns `%{name, node, env}`. Each backend is its own node, `:"#{name}@localhost"`. `Flex.Mail.send(mail, node \\ :mail@localhost)` calls `Exports.send/1` on that node with `%{from, to, subject, body}` and returns the `:gen_smtp_client.send_blocking/2` result. The backend defines `Exports` and then sleeps, the same way Checador's store backend does.

`Flex.Vapid.build/1` prepares a `BackendExs` config for `applets/flex3/backends/vapid.exs`. Options `:name` (default `"vapid"`), `:prefix` (default `"/applets/flex3"`), `:config` (default `secret/<name>.json`, JSON with `publicKey`, `privateKey`, and `subject`). Returns `%{name, node, pubkey, prefix, vars}`. `vars` includes `VAPID_PUBKEY`, `VAPID_PRIVKEY`, `VAPID_PREFIX`, and `VAPID_SUBJECT`. Each backend is its own node, `:"#{name}@localhost"`. The client calls `Exports` on that node. The page puts `prefix` on the hook as `data-prefix` and `pubkey` as `data-pubkey`. Enable calls `Notification.requestPermission` in the click. The hook registers `{prefix}/vapid.js`, recovers that scope, and disables only that scope. The backend builds the icon URL as `"#{prefix}/#{icon}.png"`. The payload is `%{title, options: %{body, icon}}`. The worker passes `options` to `showNotification`.

| Call | Effect |
| --- | --- |
| `add(sub, node \\ :vapid@localhost)` | insert or replace the row for `sub["endpoint"]`. Returns `:ok` |
| `del(sub, node \\ :vapid@localhost)` | delete that endpoint. Returns `:ok` or `{:error, :noendpoint}` |
| `one(sub, title, body, icon, node \\ :vapid@localhost)` | post the send on its own process. Returns `:ok` |
| `one_sync(sub, title, body, icon, node \\ :vapid@localhost)` | send on the caller and return the result: `:ok`, `{:error, :gone}` (that endpoint is deleted), `{:error, :nosub}`, or the error from `WebPush` |
| `all(title, body, icon, node \\ :vapid@localhost)` | post one process per subscription. Returns `:ok` |

Subscriptions are rows in the SQLite file `Terminal.fpath("@home/<name>.db3")` on the applet node (the backend calls `fpath` over RPC). The primary key is the push endpoint. `sub` is the subscription JSON encrypted with AES-256-GCM. The key is HKDF-SHA256 of the VAPID private key with info `subs3`. The endpoint column stays plaintext. The payload is encrypted with `aes128gcm`. A push service `404` or `410` deletes that endpoint. On `pushsubscriptionchange` the worker resubscribes when the browser did not, then posts the old and new subscriptions to open pages. The page deletes the old endpoint and stores the new subscription. A worker that replaces the subscription because the VAPID key changed posts the same message.

## Login and the kiosk browser

`Flex.Gauth` checks a Google ID token and stores the email in a `CubDB` named `:gauth_cubdb` at `Terminal.dpath("@home/gauth_cubdb")`.

| Function | Effect |
| --- | --- |
| `db_init/0` | starts the CubDB once |
| `db_put/1`, `db_del/1`, `db_get/1`, `db_list/0` | the email is the key. The value is `%{stamp: NaiveDateTime}` |
| `client_id/0` | `client_id` field of `applets/secret/gauth.json` |
| `push_login(socket, referer, client_id, %{"credential" => jwt})` | fetches Google `tokeninfo`, then pushes the LiveView event `gauth:href` |
| `login_url(referer, email)` | `/put?token=...` via `Terminal.encode/1`, key `"guser"`, 5 second expiry |
| `logout_url(path \\ "/")` | `/del?token=...` for the `"guser"` key |
| `push_logout/1` | pushes `gauth:href` to `logout_url()` |
| `get_spec(:any)` | auth spec whose check passes when the session has `%{email: _}` |
| `get_spec(:db)` | same, and the email must be in the CubDB |

Both specs use `key: :guser`. A failed check returns `"/login?to=<hex of the original path>"`. Pass the spec to `Terminal.view/3` as `auth:`. Checador's cloud applet uses `get_spec(:any)` on its views and `db_put/1` for the admin email.

`Flex.Login.register(path, props \\ %{})` mounts the Google button page at `path`. Props: `:label`, `:page_title`, `:page_suffix`, `:applet_name` (default `"flex3"`), `:applet_css`, `:applet_js`, `:manifest` (the document `rel="manifest"` href; omitted when nil), `:favicon` (`rel="icon"` href; omitted when nil), `:favicon_type` (defaults to `image/x-icon` in the layout when nil), `:apple_touch_icon` (`rel="apple-touch-icon"` href; omitted when nil), `:logo` (default `/applets/flex3/yeico.svg`), `:logo_class` (default `w-[4em] grayscale`), `:glogo`, `:applet_args`, `:identity` (default `true`; `false` hides Sign in with Yeico), `:identity_issuer` (default `https://identity.yeico.com`), `:identity_name` (default `Yeico Flex`). The Google button posts the LiveView event `gauth:auth`. The page reads `params["to"]` (hex) as the post-login path. Google's client id still comes from `secret/gauth.json`.

When `:identity` is true, the same page has Sign in with Yeico. `Flex.Identity` discovers the issuer, registers this login (RFC 7591: `client_name` and `redirect_uris`, no `client_id`), then starts authorization-code + PKCE with the `client_id` from that response. The redirect URI is this login's absolute URL, including `to`. Identity sends the browser back to that URL with `code` and `state`. `state` is the PKCE verifier, a dot, and that `client_id`. The new visit reads `to` as any other visit does, exchanges the code, writes the same `"guser"` session as Google (`%{email: email, sub: sub}`), and `/put` returns to the caller. The exchange waits until the LiveView connects. A cancel or a failed exchange returns to this login with no message. When `:identity` is `false`, the page ignores `identity:start` and a returned `code` and `state`.

`Flex.Browser.start/1` is the device kiosk: dbus, udev, then Weston with Cog pointed at `https://127.0.0.1`. An integer argument is the WebKit inspector port (`WEBKIT_INSPECTOR_HTTP_SERVER`). It kills leftover `cog`, `weston`, `udevd`, and `dbus-daemon` on the way in and on applet exit. The loops are tagged `browser:dbus`, `browser:udev`, `browser:weston`, `browser:monitor`. This is a device tool. It shells out to those binaries and writes `/run/weston` and `/run/dbus`.

## Inspection

`Flex.Print` writes to stdout for a remsh session. `tasks/0` calls `Applet.print_tree/1` for every started route. `views/0` lists `Terminal` handler paths. `nodes/0` lists epmd names on `127.0.0.1`. `adb/0`, `mdb/0`, and `udb/0` list those stores.

## Repo map

| Path | Role |
| --- | --- |
| `flex3.sh` | Vendor script. Copies `applets/flex3/` and itself |
| `applets/flex3.exs` | Example applet. Runs tests and enabled tryouts. A consumer reads it and does not call it |
| `applets/flex3/make.exs` | Compiles `**/*.ex` into `_build`, after purging modules compiled from this directory |
| `applets/flex3/code.exs` | Appends `_build` and purges those modules |
| `applets/flex3/lib/` | `Flex`, `Flex.Service`, `Flex.Reactor`, `Flex.Config`, `Flex.Check`, `Flex.Points`, `Flex.Backend`, `Flex.Login`, `Flex.Gauth`, `Flex.Identity`, `Flex.Mail`, `Flex.Vapid`, `Flex.Browser`, `Flex.Parse`, `Flex.Print`, `Flex.Modal`, `Flex.Keypad` |
| `applets/flex3/services/` | The `use Flex.Service` modules |
| `applets/flex3/reactors/` | `Flex.ReactorWrapper` |
| `applets/flex3/widgets/` | `Flex.ValueWidget`, `Flex.SparkWidget`, `Flex.MovingAnalogIndicator`, `Flex.DaisyWidgets` |
| `applets/flex3/modbus/` | `Modbus.*` |
| `applets/flex3/backends/` | `mail.exs`, `vapid.exs`. Run on a backend node |
| `applets/flex3/js/`, `css/`, `tailwind.config.js`, `package.json` | Source of `/applets/flex3.js` and `/applets/flex3.css` |
| `applets/flex3/tryout/` | Usage examples, one module at a time. `tryout/enabled/` selects which `flex3.exs` starts. A consumer copies a call from here |
| `applets/flex3/test/` | Scripts `flex3.exs` evaluates when the example applet starts |
| `applets/static/flex3.css`, `applets/static/flex3.js` | CLI output |

## When editing

- A new helper an applet should call goes in `applets/flex3/lib/` as `Flex.Something`. A long-running process goes in `applets/flex3/services/` and `use Flex.Service`.
- A widget that `LiveScreen.add/4` can place `use Flex.Reactor` and implements `inputs/1` and `handler/1`. Put it in `applets/flex3/widgets/`.
- `make.exs` compiles macros first by deleting beams and `_build` every time. A compile error in a `use Flex.Service` module shows up as `make.exs error` on the CLI stdout. Save twice if the diagnostic was produced while the macro beam was stale.
- Try a behavior change with `terminal dev flex3.exs` from this repo after linking the tryout you want from `tryout/enabled/`. Try a consumer with `terminal dev <applet>.exs` in that project, after `./flex3.sh update` if the library itself changed.
- `Flex.Service.call/3` only works once `setup/1` is inside `receive` and has called `ready/0`. A dep listed in `deps:` also waits on `ready/0`.
- `Flex.Check` throws. `run/2` compiles the config on the loop setup, so a bad option is an `Api.loop` restart with the throw logged as `UNHANDLED`, not a crash of the applet body. Validate with `Flex.Config.compile/3` from the script when the failure should be visible there.
- Backend code that must reach the applet uses `Api.call/4` or `Api.putcast!/2`. A `defmodule` in the backend file `use Flex.Backend` again. The `use` in the script body does not enter the module.
- `Flex.BackendExs` is the VPS and dev path. `Flex.BackendApp` is the path that has no `elixir` binary.
- CSS class names used only in a consumer have to be visible to `applets/flex3/tailwind.config.js` through `.flex3/twscan/`, or they will be absent from `flex3.css`.
- Do not vendor `applets/secret`. Do not edit `applets/flex` or `applets/flex2`.
