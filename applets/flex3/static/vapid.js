// skipWaiting activates a new worker without waiting for open tabs to close
// a different vapid pubkey unsubscribes the previous push subscription first
// If received in http://localhost:4080/ console but not shown go to:
// System Settings > Notifications > Google Chrome has "Allow Notifications"
// Check Focus / Do Not Disturb is disabled or add Chrome to the exceptions
// https://vapidkeys.com/

// A waiting worker never reaches activated, so enable's whenActive would stall.
self.addEventListener("install", (event) => {
    event.waitUntil(self.skipWaiting())
})

self.addEventListener("push", (event) => {
    console.log("SW push received")
    if (!event.data) return
    const json = event.data.json()
    event.waitUntil(self.registration.showNotification(json.title, json.options))
})

self.addEventListener("message", (event) => {
    if (typeof event.data != "string" || event.data.indexOf("subscribe:") != 0) return
    const pubkey = event.data.substring(10)
    console.log("SW subscription request", pubkey)
    event.waitUntil(subscribe(pubkey, event.ports[0]))
})

self.addEventListener("pushsubscriptionchange", (event) => {
    console.log("SW subscription change")
    event.waitUntil(replaceSubscription(event))
})

function sameKey(existing, key) {
    const current = existing && existing.options && existing.options.applicationServerKey
    if (!current) return false
    const bytes = new Uint8Array(current)
    if (bytes.length != key.length) return false
    for (let i = 0; i < bytes.length; i++) {
        if (bytes[i] != key[i]) return false
    }
    return true
}

function subscribe(pubkey, port) {
    const key = urlBase64ToUint8Array(pubkey)
    let replaced = null
    return self.registration.pushManager.getSubscription().then((existing) => {
        if (existing && !sameKey(existing, key)) {
            replaced = existing
            return existing.unsubscribe()
        }
    }).then(() => {
        return self.registration.pushManager.subscribe({
            applicationServerKey: key,
            userVisibleOnly: true,
        })
    }).then((sub) => {
        console.log("SW subscription ok")
        port.postMessage(JSON.stringify(sub))
        if (replaced) return notifyClients(replaced, sub)
    }).catch((err) => {
        console.log("SW subscription error", err)
        port.postMessage(JSON.stringify({ error: String(err) }))
    })
}

function replaceSubscription(event) {
    const oldSub = event.oldSubscription || null
    const renew = event.newSubscription
        ? Promise.resolve(event.newSubscription)
        : resubscribe(oldSub)
    return renew.then((sub) => notifyClients(oldSub, sub)).catch((err) => {
        console.log("SW subscription change error", err)
        return notifyClients(oldSub, null)
    })
}

function resubscribe(oldSub) {
    const key = oldSub && oldSub.options && oldSub.options.applicationServerKey
    if (!key) return Promise.resolve(null)
    return self.registration.pushManager.subscribe({
        userVisibleOnly: true,
        applicationServerKey: key,
    })
}

function notifyClients(oldSub, sub) {
    if (!oldSub && !sub) return Promise.resolve()
    return self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((clients) => {
        const message = {
            type: "pushsubscriptionchange",
            old: oldSub ? oldSub.toJSON() : null,
            next: sub ? sub.toJSON() : null,
        }
        for (const client of clients) client.postMessage(message)
    })
}

function urlBase64ToUint8Array(base64String) {
    var padding = "=".repeat((4 - base64String.length % 4) % 4)
    var base64 = (base64String + padding)
        .replace(/\-/g, "+")
        .replace(/_/g, "/")
    var rawData = atob(base64)
    var outputArray = new Uint8Array(rawData.length)
    for (var i = 0; i < rawData.length; ++i) {
        outputArray[i] = rawData.charCodeAt(i)
    }
    return outputArray
}
