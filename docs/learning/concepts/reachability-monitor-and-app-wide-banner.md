### A reachability monitor with debounce, and an app-wide banner in `MaterialApp.builder`

| Field | Value |
|---|---|
| File | `lib/core/connectivity/connectivity_monitor.dart`, `offline_banner.dart`, `lib/app/app.dart` |
| Class / method | `ConnectivityMonitor.checkNow`, `OfflineBannerHost`, `MaterialApp.router(builder: ...)` |
| Explanation | "Online" is decided by asking the server a tiny question, not by looking at the network interface. One failed answer is not enough to say offline (it could be one slow request), so the monitor waits for two failures in a row. `MaterialApp.builder` wraps every page of the router, so a widget placed there appears on every screen. |
| Why it is used here | NFR-14 asks for one banner "Offline: last updated hh:mm" over the cached lists, without blocking reads or typed data. A per-screen banner would be copied into every feature. |
| How it works in Porta | `AppDependencies.connectivity` is created for the Supabase backend only. `PortaApp` starts it with the first frame and puts `OfflineBannerHost` around the router. While offline a banner takes its own height above the page; the page keeps the same place in the widget tree, so its state is not lost. |
| Possible exam question | Why does the banner use a health request of the server instead of the phone's network state? |
