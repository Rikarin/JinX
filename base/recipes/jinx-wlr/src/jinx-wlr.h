/*
 * jinx-wlr — the C side of JinX's compositor.
 *
 * JinX's compositor is to be written in Sable. This library is the part that cannot
 * be: it owns the wlroots objects, the wl_listener structs that wlroots'
 * signals require, and the struct field accesses that would otherwise force
 * the managed side to hard-code an ABI layout that changes every wlroots
 * release.
 *
 * The split is mechanism here, policy there. Nothing in this file decides
 * where a window goes, what has focus, or what a key combination means; it
 * reports that those things happened and offers the operations to act on
 * them. Every function below is either "tell me what happened" (the callback
 * table) or "make this happen" (everything else).
 *
 * Handles are opaque pointers. the compositor holds them as such and never dereferences
 * one, which is what keeps this interface stable across a wlroots upgrade:
 * when a struct grows a field, this file is recompiled and the managed side
 * does not change.
 */
#ifndef JINX_WLR_H
#define JINX_WLR_H

#include <stdbool.h>
#include <stdint.h>

struct jinx_wlr_server;

/* Matches enum wlr_input_device_type, restated so the managed side has a
 * documented contract rather than a copy of someone else's enum. */
enum jinx_wlr_input_type {
    JINX_WLR_INPUT_KEYBOARD = 0,
    JINX_WLR_INPUT_POINTER = 1,
    JINX_WLR_INPUT_TOUCH = 2,
    JINX_WLR_INPUT_TABLET = 3,
    JINX_WLR_INPUT_OTHER = 4,
};

/*
 * Everything the compositor is told about. Called from the Wayland event
 * loop, on its thread, never re-entrantly.
 *
 * A null entry is treated as "not interested" — except `key`, where null
 * means every key goes to the focused client.
 */
struct jinx_wlr_callbacks {
    void (*output_added)(void *output, int32_t width, int32_t height,
                         int32_t refresh_mhz, const char *name);
    void (*output_removed)(void *output);

    void (*toplevel_added)(void *toplevel);
    void (*toplevel_mapped)(void *toplevel);
    void (*toplevel_unmapped)(void *toplevel);
    void (*toplevel_removed)(void *toplevel);

    /* The client asked to be dragged or resized — usually because the user
     * grabbed its own decorations. Whether that is honored is policy. */
    void (*toplevel_request_move)(void *toplevel);
    void (*toplevel_request_resize)(void *toplevel, uint32_t edges);

    /*
     * Return true to keep the key. This is how the managed side owns
     * keybindings: what it does not claim is forwarded to the focused client,
     * and the decision is made per keypress rather than by registering a
     * table here.
     */
    bool (*key)(uint32_t keysym, uint32_t modifiers, bool pressed);

    /* The cursor has already moved; these report where it ended up. What to
     * do about it — drag a window, or pass the motion to whatever is under
     * the pointer — is the caller's decision. */
    void (*pointer_motion)(double lx, double ly, uint32_t time_msec);
    void (*pointer_button)(uint32_t button, bool pressed, uint32_t time_msec);

    void (*input_added)(int32_t type, const char *name);

    /* --- jinx-shell-v1 -------------------------------------------------
     *
     * A client declared how it wants to be decorated. The compositor has
     * already recorded the geometry — these say that it changed, so the
     * managed side can re-evaluate whatever it derives from it.
     */
    void (*toplevel_decorated)(void *toplevel, uint32_t shadow_style, int32_t corner_radius);
    /* A control's hit zone moved, or was withdrawn (width and height zero). */
    void (*toplevel_control)(void *toplevel, uint32_t control,
                             int32_t x, int32_t y, int32_t width, int32_t height);

    /* --- jinx-menu-v1 --------------------------------------------------
     *
     * The menu model, delivered one item at a time on commit rather than as a
     * structure, because a structure would have to be allocated on one side of
     * the boundary and freed on the other. `menu_item` is called once per item
     * in tree order, bracketed by menu_begin/menu_end — so the managed side
     * rebuilds its own model without either side owning the other's memory.
     *
     * The handle is a *menu*, not a window. A menu belongs to a client and is
     * shown for every window that client owns, so there is often no one window
     * to name — and an application with nothing open still has a menu bar.
     * Which menu a given window is under is jinx_wlr_toplevel_menu.
     */
    void (*menu_begin)(void *menu);
    void (*menu_item)(void *menu, uint32_t id, uint32_t parent, uint32_t kind,
                      uint32_t state, uint32_t keysym, uint32_t modifiers,
                      const char *label);
    void (*menu_end)(void *menu, uint32_t item_count);
    void (*menu_removed)(void *menu);
};

/* --- lifecycle ---------------------------------------------------------- */

/* log_level maps to enum wlr_log_importance: 0 silent, 1 error, 2 info, 3 debug. */
struct jinx_wlr_server *jinx_wlr_create(const struct jinx_wlr_callbacks *callbacks,
                                            int log_level);

/*
 * Creates the Unix socket and starts the backend: this is where DRM master is
 * taken and the outputs appear. Returns false if there is nothing to run on.
 *
 * socket_name is the name under XDG_RUNTIME_DIR, or NULL to take the first
 * free one. A fixed name is what lets a unit file name the display in advance;
 * it fails rather than silently picking another if that name is in use, which
 * is the useful behavior when something is already running.
 */
bool jinx_wlr_start(struct jinx_wlr_server *server, const char *socket_name);

/* The WAYLAND_DISPLAY value clients need. Valid until destroy. */
const char *jinx_wlr_socket(struct jinx_wlr_server *server);

/* Runs the event loop. Returns when terminate is called or the display dies. */
void jinx_wlr_run(struct jinx_wlr_server *server);
void jinx_wlr_terminate(struct jinx_wlr_server *server);
void jinx_wlr_destroy(struct jinx_wlr_server *server);

/* --- outputs ------------------------------------------------------------ */

void jinx_wlr_output_size(void *output, int32_t *width, int32_t *height);

/* --- toplevels ---------------------------------------------------------- */

/* Both may be null: a client is not obliged to set either, and several
 * toolkits set the title only after the first frame. */
const char *jinx_wlr_toplevel_title(void *toplevel);
const char *jinx_wlr_toplevel_app_id(void *toplevel);

void jinx_wlr_toplevel_set_position(void *toplevel, int32_t x, int32_t y);
void jinx_wlr_toplevel_set_size(void *toplevel, int32_t width, int32_t height);

/* Position in layout coordinates, size from the client's declared geometry —
 * which is the window as the user sees it, excluding whatever invisible
 * margin the toolkit uses for its shadows. */
void jinx_wlr_toplevel_get_box(void *toplevel, int32_t *x, int32_t *y,
                                 int32_t *width, int32_t *height);

/* Raise, activate, and give keyboard focus. One call because a window that is
 * raised without being activated, or activated without being raised, is a bug
 * every compositor writes once. */
void jinx_wlr_toplevel_focus(void *toplevel);
void jinx_wlr_toplevel_close(void *toplevel);

/* --- decorations, from jinx-shell-v1 ---------------------------------- */

/*
 * Which control's hit zone contains this point, or -1 for none. Coordinates
 * are surface-local. The compositor keeps the zones because it receives them;
 * deciding what a click on one means stays with the caller.
 */
int32_t jinx_wlr_toplevel_control_at(void *toplevel, int32_t x, int32_t y);

/* Tell a client the pointer entered, moved between, or left its controls, and
 * that one was operated. Both are events the client cannot generate itself. */
void jinx_wlr_toplevel_send_control_hover(void *toplevel, int32_t control, uint32_t state);
void jinx_wlr_toplevel_send_control_activated(void *toplevel, int32_t control);

/* True if the point is inside the client's declared drag region — the title
 * bar, usually — and so should move the window rather than reach the client. */
bool jinx_wlr_toplevel_in_drag_region(void *toplevel, int32_t x, int32_t y);

/* --- menus, from jinx-menu-v1 ----------------------------------------- */

/*
 * The menu bar this window is under, or null if neither it nor its client has
 * exported one.
 *
 * Resolution is the window's own override first, then its client's bar. Two
 * lookups, and no third: what to show when there is neither is the shell's
 * decision, not this library's, and null is how that question gets asked.
 *
 * Valid until the menu's client destroys it, which is reported by menu_removed.
 * Call it on focus change rather than caching it — and notice that switching
 * between two windows of one application returns the same handle both times,
 * which is exactly the property that keeps the bar from being rebuilt.
 */
void *jinx_wlr_toplevel_menu(void *toplevel);

/* Tell the client the user chose an item, or that a submenu is opening. The
 * handle is a menu, from jinx_wlr_toplevel_menu or from a menu callback. */
void jinx_wlr_menu_send_activated(void *menu, uint32_t id);
void jinx_wlr_menu_send_about_to_show(void *menu, uint32_t id);
void jinx_wlr_menu_send_closed(void *menu);

/* --- pointer ------------------------------------------------------------ */

void jinx_wlr_cursor_position(struct jinx_wlr_server *server, double *lx, double *ly);

/* Topmost toplevel at these layout coordinates, or null. */
void *jinx_wlr_toplevel_at(struct jinx_wlr_server *server, double lx, double ly);

/* Send enter/motion to whatever is under the cursor, or clear pointer focus if
 * that is nothing. The normal thing to do when not dragging a window. */
void jinx_wlr_pointer_passthrough(struct jinx_wlr_server *server, uint32_t time_msec);

#endif /* JINX_WLR_H */
