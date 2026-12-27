# Qt Widgets / KDE Breeze vs Sati — capability map

Scope: desktop GUI features in Qt Widgets with Breeze and commonly used KDE widgets, compared with Sati `38f26b9`. Qt Quick and the rest of Qt are outside this comparison. **Available** means a Sati library feature exists; it does not mean identical behavior, visuals, or support on every backend. **Partial** means narrower behavior or platform coverage. **Compose** means the app builds it from Sati primitives. **Missing** means no equivalent public capability found.

## Widgets and application UI

| Capability | Qt / KDE examples | Sati |
|---|---|---|
| Buttons and toggles | Push/tool buttons, checkbox (including mixed), radio | **Available:** push/icon/tool buttons, mixed-state checkbox, toggles, radio groups, segmented controls. |
| Ranges and values | Sliders, dials, spin boxes, progress bars | **Available:** slider/range slider, dial, integer/decimal spin boxes, progress and spinner; KDE rating control. |
| Dropdowns and pickers | Combo box, editable combo, completion, QColorDialog | **Available:** dropdown, searchable picker, KDE editable combo and color controls. **Partial:** no general equivalent of Qt's reusable completer across views/editors. |
| Dates and shortcuts | Date/time editors, calendar, key-sequence editor | **Available:** KDE date and time controls, calendar, date combo and shortcut recorder. |
| Structure and navigation | Tabs, splitter, layouts, group box, toolbar, status bar | **Available:** tabs, splitters, forms, groups, toolbar, side-by-side/stacked boxes. **Compose:** app status bar, responsive page layouts, wizard flows. |
| Desktop shell | `QMainWindow` dock panels, movable toolbars, saved layout, MDI | **Compose / missing:** fixed panels are composable; no equivalent docking, floating/re-docking, saved main-window arrangement or MDI suite found. |
| Menus and overlays | Menu bar, menus, context menus, tooltips, popups | **Available:** Sati and Breeze menu/popup controls, tooltips, anchored popovers, modals. **Partial:** nested focus and native menu behavior vary; OS menus are platform-dependent. |
| Item views | Lists, trees, tables, sorting/filtering, delegates, inline editing, filesystem views | **Available:** lists, virtual lists, trees, tables and KDE-styled rows. **Partial:** app supplies richer sorting/filtering, selection/editing and data adapters; no general Qt model/delegate/proxy or filesystem-view equivalent found. |
| Feedback and helper UI | Progress indicators, message boxes, KDE inline messages | **Available:** alerts, banners, badges, toasts, inline messages, collapsible groups. |
| Form dialogs | Open/save/folder, color, font, messages, custom modal | **Available:** file/folder and color APIs, alerts and custom dialogs. **Partial:** native availability varies; the showcase font dialog is example code, not a general `QFontDialog` equivalent. |

## Text, input and desktop

| Capability | Qt / KDE baseline | Sati |
|---|---|---|
| Text fields and editors | Single/multiline, selection, password, search, validation, undo/redo | **Available:** single/multiline and selectable text, search, password, numeric editing and editor undo. **Partial:** no general Qt-style validator/completer API; use control/app-specific behavior. |
| Rich text and documents | `QTextDocument`, rich editing, spans, document I/O, print | **Partial:** rich marks, links and block types. No general `QTextDocument` equivalent, arbitrary per-span colors/backgrounds, or equivalent document/print workflow found. |
| International text | Bidirectional layout, mixed scripts, selection and cursor positioning | **Partial:** shaping, fallback and RTL direction flag. Full mixed-direction layout and equivalent caret/selection behavior are not established on Linux. |
| Keyboard, pointer and touch | Focus, shortcuts, native key events, touch and gestures | **Available:** focus, pointer/wheel, shortcut queries, raw keys, touch primitives. **Partial:** composition, modifier and repeat fidelity on Wayland; platform-dependent gesture support. |
| IME and dead keys | Input method integration and platform composition | **Partial:** Wayland IME for Sati text widgets; custom typing surfaces and non-IME dead-key composition have gaps. |
| Clipboard and drag/drop | Text/MIME clipboard, selections, drag/drop | **Available:** clipboard, internal drag/drop, native external transfers, optional Wayland primary selection. **Partial:** supported payloads and platform behavior differ. |
| Windows and DPI | Multiple windows, modal parents, fullscreen, display/scale handling | **Available:** multiple windows, parent/modal and popup APIs, native Wayland scaling. **Partial:** Wayland fullscreen entry/state and some compositor fallbacks are missing. |
| Desktop services | Tray, system dialogs, URLs, platform theme services | **Available / platform-dependent:** tray, dialogs, URL opening, theme/platform preferences. |
| Desktop accessibility | Accessible names, roles, states, actions and screen readers | **Missing on Linux desktop:** no AT-SPI bridge found. Android text accessibility is a separate, narrower feature. |
| Localization | Translation catalogs/tooling, locale number/date/collation behavior | **Partial:** Sati has numeric locale helpers and date/time widgets. App supplies translations, pluralization, localized catalogs and broader locale services. |

## Drawing and styling

| Capability | Qt / KDE baseline | Sati |
|---|---|---|
| Theme and style | Platform styles, Breeze, palettes, standard icons, stylesheets | **Available:** Breeze-style widget kit, style and palette customization. **Partial:** no general Qt stylesheet/style-plugin equivalent; Breeze appearance and interaction are not established as 1:1. |
| Fonts, images and custom drawing | Fonts, pixmaps/images, QPainter paths and transforms | **Available:** fonts/fallback, image loading and RGBA upload, shapes, custom canvas, opacity/shadows and animation. **Partial:** renderer-specific limits and no general QPainter-equivalent feature set. |
| Charts, keyboards and specialized graphics | Custom QWidget/QPainter drawing, or separate modules | **Compose:** draw charts, keyboard geometry and overlays with Sati primitives. These are not native GUI backend gaps. |
| Printing and PDF | Qt Print Support, print preview, PDF paint target | **Missing:** no corresponding built-in Sati printing/PDF suite found. |

**For keybr:** Buttons, forms, lists, popups, dialogs and custom drawing are already available. The main remaining capability gaps are typing-grade input/IME, mixed-direction text, real Wayland fullscreen and Linux screen-reader support. Qt docking, MDI and printing are comparison gaps, not requirements found in the keybr UI.

Evidence: Sati’s [widget API](../sati/docs/api/widgets.md), [core API](../sati/docs/api/core.md), [rendering API](../sati/docs/api/rendering.md), and [KDE showcase plan](../sati/docs/kde-showcase-parity-plan.md). Platform-specific details are tracked separately in [WAYLAND-GAPS.md](./WAYLAND-GAPS.md). This is a source capability inventory, not a new runtime parity test.
