function upload(hook, sub) {
    if (typeof sub == "string") {
        try {
            sub = JSON.parse(sub)
        } catch (err) {
            console.log("App subscription error", err)
            return
        }
    }
    if (!sub || sub.error || !sub.endpoint) {
        console.log("App subscription none")
        hook.pushEvent("hook:vapid", { subscribed: false })
        return
    }
    console.log("App subscription upload")
    sub.subscribed = true
    hook.pushEvent("hook:vapid", sub)
}

function workerPrefix(hook) {
    const prefix = hook.el.dataset.prefix || "/applets/flex3"
    return prefix.replace(/\/$/, "")
}

function recover(hook) {
    const prefix = workerPrefix(hook)
    navigator.serviceWorker.getRegistration(prefix + "/").then((reg) => {
        if (!reg) return null
        return reg.pushManager.getSubscription()
    }).then((sub) => {
        upload(hook, sub ? sub.toJSON() : null)
    }).catch((err) => {
        console.log("App subscription error", err)
    })
}

function whenActive(reg) {
    if (reg.active) return Promise.resolve(reg.active)
    const worker = reg.installing || reg.waiting
    if (!worker) return Promise.reject(new Error("no service worker"))
    return new Promise((resolve, reject) => {
        const done = () => {
            if (worker.state == "activated") resolve(worker)
            else if (worker.state == "redundant") reject(new Error("redundant"))
        }
        worker.addEventListener("statechange", done)
        done()
    })
}

function sameScope(registration, prefix) {
    // scope of {prefix}/vapid.js is {prefix}/
    const path = new URL(registration.scope).pathname.replace(/\/$/, "")
    return path == prefix
}

export default {
    mounted() {
        // server side triggering from gesture for safari
        this.handleEvent("vapid:enable", (params) => {
            console.log("App requesting permission")
            Notification.requestPermission((result) => {
                console.log("App permission", result)
                if (result != "granted") return
                const channel = new MessageChannel()
                const prefix = workerPrefix(this)
                channel.port1.onmessage = (event) => upload(this, event.data)
                navigator.serviceWorker
                    .register(prefix + "/vapid.js").then((reg) => {
                        console.log("App sw register OK")
                        return whenActive(reg)
                    }).then((worker) => {
                        worker.postMessage(`subscribe:${params.pubkey}`, [channel.port2])
                    }).catch((err) => {
                        console.log("App sw register ERROR", err)
                    });
            })
        })
        this.handleEvent("vapid:disable", (_params) => {
            console.log("App sw unregistering...")
            const hook = this
            const prefix = workerPrefix(hook)
            navigator.serviceWorker.getRegistrations().then((registrations) => {
                const pending = []
                for (const registration of registrations) {
                    if (!sameScope(registration, prefix)) continue
                    pending.push(
                        registration.pushManager.getSubscription().then((subscription) => {
                            if (subscription) return subscription.unsubscribe()
                        }).then(() => registration.unregister())
                    )
                }
                return Promise.all(pending)
            }).then(() => {
                upload(hook, null)
            }).catch((err) => {
                console.log("App subscription error", err)
                upload(hook, null)
            })
        })
        recover(this)
    },
    reconnected() {
        recover(this)
    }
}
