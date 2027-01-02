---
name: umbriel-control
description: Operate the logged-in Umbriel Wayland desktop with Umbriel IPC, wlrctl, and wtype — inspect screenshots, manage windows/workspaces, and use pointer or keyboard input.
---

# Umbriel Desktop Control

Use the compositor's IPC for window and workspace operations, `wlrctl` for pointer input, and `wtype` for keyboard input. Ground each action in a fresh screenshot and verify the result.

## Preconditions

1. Confirm the shell can reach the user's active Umbriel session: check `WAYLAND_DISPLAY` and `XDG_RUNTIME_DIR`, and confirm `umbriel`, `wlrctl`, and `wtype` resolve.
2. Check `umbriel --help`, `umbriel msg --help`, `wlrctl --help`, and `wtype --help` when command syntax or version is uncertain. Use the installed version's help rather than guessing flags.
3. When `wayland-info` is available, check for `zwlr_virtual_pointer_manager_v1` and `zwp_virtual_keyboard_manager_v1`. If the session variables or Umbriel IPC socket are missing, Pi is outside or disconnected from the logged-in session. If a virtual-input protocol is missing, report that protocol support or compositor policy is the blocker; do not infer that the session itself is absent. Do not work around either case with root or raw device access.

## Interaction loop

1. **Observe:** capture the current screen with Umbriel's screenshot IPC. Check installed help if the command syntax or output location is uncertain. Prefer output/window/region capture; use `umbriel msg screenshot-all --save-to-file` only when the full desktop is needed. Inspect the saved image with the available image-capable workflow, then remove only the screenshot file created for this inspection unless the user asks to keep it. Never infer UI state from an old screenshot.
2. **Prefer semantic control:** use Umbriel IPC to inspect and manipulate windows, focus, and workspaces. Query the installed action/help list before using an unfamiliar action.
3. **Use pointer input sparingly:** `wlrctl pointer move DX DY` is relative movement; use `pointer click` and `pointer scroll` for buttons and scrolling. Check the screenshot again before a precision click. Account for monitor layout and scaling; do not assume screenshot pixels equal logical pointer coordinates.
4. **Type only after verifying focus:** use `wtype` for text and key presses. Re-screenshot after focus changes and before entering text into a sensitive or consequential field.
5. **Verify:** take another screenshot after each meaningful action or short action batch. If the result is ambiguous, stop and ask rather than stacking blind inputs.

## Safety

- Operate only the user's active, unlocked desktop. Stop if the session is locked, disconnected, or the target cannot be identified.
- Do not type passwords, tokens, or other secrets into UI fields. Do not confirm purchases, send messages, delete data, or perform other consequential actions without explicit user confirmation.
- Pointer and keyboard injection affects the whole desktop, not just the focused application. Re-check focus before every typing action and keep action batches short.
- If a required command is missing, do not install it ad hoc. Follow the `nix-first` skill and ask before changing the system configuration.
