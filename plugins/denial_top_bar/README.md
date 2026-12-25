# Top bar plugin

Provides a `ShellSurface` for its UI and an exclusive `ShellWorkArea` for its
native reservation. The plugin reads layout preferences and declares its own
edge, thickness, selected outputs and fullscreen/overview visibility policy.
All platform access uses the public SDK. See [plugin development](../../docs/PLUGIN_DEVELOPMENT.md).

The theme picks its shape (`topBar.style`): `pills`, or `line`, in
`lib/src/desktop_system_bar_line*.dart`. The line folds into a More menu as it
narrows (`_LineMeasure`), and also shows the composition's `ShellStatusMark`s.
