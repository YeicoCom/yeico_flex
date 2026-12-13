// A reconnect rejoins the old LiveView. Reload so the page mounts again.
export default {
    reconnected() {
        window.location.reload()
    }
}
