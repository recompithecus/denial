# Top bar plugin

Provides a `ShellSurface` for its UI and an exclusive `ShellWorkArea` for its
native reservation. The plugin reads layout preferences and declares its own
edge, thickness, selected outputs and fullscreen/overview visibility policy.
All platform access uses the public SDK. See [plugin development](../../docs/PLUGIN_DEVELOPMENT.md).

The theme picks its shape (`components.topBar`): `cards`, or `strip`, in
`lib/src/strip/`. The strip's layout is `planStrip` (`strip_plan.dart`), a pure
function of its length; it also shows the composition's `ShellStatusMark`s.
