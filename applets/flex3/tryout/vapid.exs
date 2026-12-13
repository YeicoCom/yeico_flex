use Terminal.Live

path = "/"
vapid = Flex.Vapid.build()

Flex.BackendExs.new()
|> Flex.BackendExs.set(route: "flex3/backends/vapid.exs")
|> Flex.BackendExs.set(name: vapid.name)
|> Flex.BackendExs.set(env: vapid.vars)
|> Flex.BackendExs.run(rdms: 1000, name: "vapid")

view = fn assigns ->
  ~H"""
  <div id="main-view" phx-hook="Vapid" data-prefix={@prefix} data-pubkey={@pubkey}
    class="flex flex-col h-screen items-center justify-center bg-base-100 text-base-content">
    <div id="main-panel" class="flex flex-col px-8 py-4 gap-4">
      <div id="vapid_status" class="text-sm text-center">{if(@sub, do: "Subscribed", else: "Not subscribed")}</div>
      <button phx-click="click:test" disabled={!@backend} class="daisy-btn daisy-btn-outline">Test Notification</button>
      <button data-vapid-enable disabled={!@backend} class="daisy-btn daisy-btn-outline">Enable Notification</button>
      <button phx-click="click:disable" disabled={!@backend} class="daisy-btn daisy-btn-outline">Disable Notification</button>
    </div>
  </div>
  """
end

handler = fn
  {:mount, socket, state} ->
    socket = assign(socket, applet_css: "/applets/flex3.css")
    socket = assign(socket, applet_js: "/applets/flex3.js")
    socket = assign(socket, page_suffix: " · Flex")
    socket = assign(socket, page_title: "Vapid")
    state = Map.put(state, :backend, Api.subget!("backend:vapid"))
    state = Map.put(state, :prefix, vapid.prefix)
    state = Map.put(state, :pubkey, vapid.pubkey)
    state = Map.put(state, :sub, nil)
    {socket, state}

  {:params, socket, state, _params, _uri} ->
    {socket, state}

  {:render, _assigns, state} ->
    view.(state)

  {:event, socket, state, event = "hook:vapid", params} ->
    subscribed = params["subscribed"] == true
    old = params["oldEndpoint"]
    Log.debug(event: path, event: event, subscribed: subscribed)

    state =
      if subscribed do
        sub = Map.drop(params, ["subscribed", "oldEndpoint"])

        if old != sub["endpoint"], do: Flex.Vapid.del(%{"endpoint" => old})

        Flex.Vapid.add(sub)
        Map.put(state, :sub, sub)
      else
        Flex.Vapid.del(%{"endpoint" => old})
        Map.put(state, :sub, nil)
      end

    {socket, state}

  {:event, socket, state = %{sub: sub}, event = "click:test", params} when not is_nil(sub) ->
    Log.trace(event: path, event: event, params: params)
    Flex.Vapid.one(sub, "Testing 1,2,3", "Hello", "gray")
    {socket, state}

  {:event, socket, state = %{sub: sub}, event = "click:disable", params} ->
    Log.trace(event: path, event: event, params: params)
    socket = push_event(socket, "vapid:disable", %{})
    state = Map.put(state, :sub, nil)
    if sub, do: Flex.Vapid.del(sub)
    {socket, state}

  {:event, socket, state, event, params} ->
    Log.trace(event: path, event: event, params: params)
    {socket, state}

  {:info, socket, state, event = {"backend:vapid", _, value}} ->
    Log.trace(view: path, info: event)
    state = Map.put(state, :backend, value)
    {socket, state}

  {:info, socket, state, event} ->
    Log.trace(info: path, event: event)
    {socket, state}

  {:close, _socket, _state, _reason} ->
    :ok
end

Terminal.view(path, handler)
