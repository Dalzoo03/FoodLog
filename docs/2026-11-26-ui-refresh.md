# FoodLog UI refresh

Scope: native SwiftUI presentation only. Existing store, schema, permission/notification policy, confirmation and deletion behavior remain the authority.

Design: a personal meal journal with forest green (#245440), light green-grey page (#F2F5F3), white paper, sage (#E2EBE5), readable ochre (#87501D), and dark ink (#20352C). Dark mode uses equivalent semantic surfaces. System rounded headings and native body type support Dynamic Type. The memorable element is a date stamp alongside the written meal note; no fake food photography, new filters, or placeholder user data in production.

Layout: left-aligned masthead → short journal introduction and primary record action → candidate shortcut if needed → dated entries. Restaurant rows present name/address and detection intent. Confirmation uses a distinct ochre status and explicit primary confirmation action. Detail/editor/settings screens reuse the same page/surface treatment. Native tab bar, forms and destructive confirmation dialogs remain.

Files: DiaryViews.swift, Editors.swift, DetectionView.swift, FoodLogApp.swift; new FoodLogStyle.swift and its project source reference; UI screenshot/navigation tests. No model/store/service mutations.

Verification: existing store+UI suite, fresh simulator screenshots for empty/populated/candidate/editor screens, dark appearance and accessibility text size, unsigned iOS Release build. User data must not be reset; use a separate simulator for visual QA. No Figma source file supplied; implement directly in existing SwiftUI app.

## Review refinements

- Keep year visible in every record row, including restaurant history; month/day stamps supplement the full date.
- Give the primary button a dedicated forest fill and white label in both appearances. Use pale green only for dark-mode links and secondary emphasis.
- At accessibility text sizes, hide the decorative heading symbol and date stamp to leave more width for content. The full date remains visible in the row.
- Preserve native editing, deletion confirmation, save failure handling and candidate confirmation actions. The pending shortcut only selects the existing candidate tab.
- UI tests use unique restaurant names/memos and avoid assuming there is exactly one pending candidate, so reruns can preserve existing test data.
- Set actual simulator appearance for dark-mode visual QA; the `AppleInterfaceStyle` launch argument did not change appearance in this runtime and is no longer used as dark-mode evidence.

## Verification environment

The original project path blocked Xcode in `NSFileCoordinator` while opening the wrapped workspace. No source errors had been reported. Verification continued from an isolated temporary copy of the 16 app/test/project files, with SHA-256 equality checked against the work folder. No system service, user data or original project was reset. Final results and screenshots are recorded in `../VALIDATION.md`.
