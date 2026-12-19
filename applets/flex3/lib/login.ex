defmodule Flex.Login do
  use Terminal.Live

  # both nowraps came from absolute position approach and left to reflect intent but not needed under grid layout
  # google button layout problems become evident when running on flex.yeico.com as opposed to localhost:4080
  # grid layout with both divs in same cell fixes the absolute positioning failing to calculate parent height
  # working with opacity instead of hidded minimizes relayout flickers
  # make the overlapping button large enough to minimize relayout flickers
  # see notices in gauth.js
  defp render(assigns) do
    ~H"""
    <div id="gauth_main" phx-hook="Gauth" class="flex flex-col items-center justify-center h-screen gap-2 bg-base-300">
      <div id="gauth_panel" class="flex flex-col items-center justify-center px-24 py-8 rounded bg-base-100 text-base-content">
        <img :if={@logo} src={@logo} class={@logo_class}/>
        <div :if={@label} class="text-3xl">{@label}</div>
        <div id="gauth_button_panel" phx-update="ignore" class="flex flex-col items-center justify-center pt-2">
          <div id="g_id_onload" data-auto_prompt="false" data-callback="gauthHandleResponse" data-client_id={@client_id}/>
          <div id="gauth_button_layers" class="opacity-0 grid grid-cols-1 place-items-center">
            <div id="gauth_button_original" class="g_id_signin opacity-0 col-start-1 row-start-1"/>
            <div id="gauth_button_custom"
              class="opacity-0 w-full h-full col-start-1 row-start-1 pointer-events-none daisy-btn daisy-btn-outline daisy-btn-sm flex flex-nowrap items-center gap-1">
              <img :if={@glogo} src={@glogo} class="w-[1.5em] grayscale"/>
              <div class="text-nowrap text-sm">Sign in with Google</div>
            </div>
          </div>
        </div>
        <button :if={@identity} type="button" phx-click="identity:start" class="daisy-btn daisy-btn-outline daisy-btn-sm mt-2 h-10 px-5 flex flex-nowrap items-center justify-center gap-1 hover:border-current hover:bg-transparent hover:text-base-content">
          <img src="/applets/flex3/yeico.svg" alt="" class="w-[1.5em] grayscale"/>
          <div class="text-nowrap text-sm">Sign in with Yeico</div>
        </button>
      </div>
    </div>
    """
  end

  def handler(path, props) do
    fn
      {:mount, socket = %{assigns: %{params: params}}, state} ->
        applet = props[:applet_name] || "flex3"
        referer = Base.decode16!(params["to"] || "2F")
        socket = assign(socket, applet_css: props[:applet_css] || "/applets/#{applet}.css")
        socket = assign(socket, applet_js: props[:applet_js] || "/applets/#{applet}.js")
        socket = assign(socket, applet_manifest: props[:manifest])
        socket = assign(socket, favicon_url: props[:favicon])
        socket = assign(socket, favicon_type: props[:favicon_type])
        socket = assign(socket, apple_touch_icon: props[:apple_touch_icon])
        socket = assign(socket, page_suffix: props[:page_suffix] || " · Flex")
        socket = assign(socket, page_title: props[:page_title] || "Login")
        socket = assign(socket, applet_args: props[:applet_args])
        state = Map.put(state, :glogo, props[:glogo] || "/applets/#{applet}/gauth.svg")
        state = Map.put(state, :logo, props[:logo] || "/applets/flex3/yeico.svg")
        state = Map.put(state, :logo_class, props[:logo_class] || "w-[4em] grayscale")
        state = Map.put(state, :label, props[:label] || "Flex")
        state = Map.put(state, :client_id, Flex.Gauth.client_id())
        state = Map.put(state, :referer, referer)
        state = Map.put(state, :path, path)
        state = Map.put(state, :base, nil)
        state = Map.put(state, :identity, props[:identity] != false)
        state = Map.put(state, :identity_issuer, props[:identity_issuer] || Flex.Identity.issuer())
        state = Map.put(state, :identity_name, props[:identity_name] || Flex.Identity.client_name())
        state = Map.put(state, :done?, false)
        {socket, state}

      {:params, socket, state, params, uri} ->
        state = %{state | base: Flex.Identity.base(uri) || state.base}
        returned(socket, state, params)

      {:render, _assigns, state} ->
        render(state)

      {:event, socket, state = %{referer: referer, client_id: client_id}, "gauth:auth", params} ->
        socket = Flex.Gauth.push_login(socket, referer, client_id, params)
        {socket, state}

      {:event, socket, state = %{identity: true}, "identity:start", _params} ->
        case Flex.Identity.start(socket, state) do
          {:ok, socket} -> {socket, state}
          {:error, _message} -> {socket, state}
        end

      {:event, socket, state, _event, _params} ->
        {socket, state}

      {:info, socket, state, _event} ->
        {socket, state}

      {:close, _socket, _state, _reason} ->
        :ok
    end
  end

  def register(path, props \\ %{}) do
    Terminal.view(path, handler(path, props))
  end

  # Identity sends the browser back to this login, `to` included. This mount
  # reads `to` the same way a fresh visit does, then `/put` returns to the caller.
  defp returned(socket, %{done?: true} = state, _params), do: {socket, state}

  defp returned(socket, %{identity: true, base: base, path: path, referer: dest, identity_issuer: issuer} = state, %{
         "code" => code,
         "state" => oauth_state
       })
       when is_binary(base) and is_binary(code) and is_binary(oauth_state) and socket.assigns.connected? do
    redirect_uri = Flex.Identity.redirect_uri(base, path, dest)

    case Flex.Identity.parts(oauth_state) do
      {verifier, client_id} ->
        case Flex.Identity.finish(code, verifier, redirect_uri, issuer, client_id, dest) do
          {:ok, url} -> {redirect(socket, to: url), %{state | done?: true}}
          {:error, _message} -> {redirect(socket, to: again(path, dest)), %{state | done?: true}}
        end

      nil ->
        {redirect(socket, to: again(path, dest)), %{state | done?: true}}
    end
  end

  defp returned(socket, state, _params), do: {socket, state}

  defp again(path, dest) do
    path <> "?" <> URI.encode_query(%{"to" => Base.encode16(dest || "/")})
  end
end
