// Flutter's loader carries a wasm allowlist that trusts only Blink:
//
//   {blink: true, gecko: false, webkit: false, unknown: false}
//
// Safari and Firefox therefore never reach main.dart.wasm, however capable
// they are. They fall through to the JavaScript build, which this project
// replaces with the refusal in tool/web_js_fallback.js, so the web app has
// been Chromium-only — iPhones included, since every iOS browser is WebKit
// underneath and Chrome there is no exception.
//
// Opting both engines in hands the decision back to a capability check. The
// loader still requires WasmGC for the dart2wasm build and WebGL for skwasm,
// and still falls through when either is missing; this widens who gets asked,
// it does not lower the bar.
{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    wasmAllowList: {webkit: true, gecko: true},
  },
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
});
