### Accessibility guidelines as widget tests (`meetsGuideline`)

| Field | Value |
|---|---|
| File | `test/helpers/accessibility.dart`, `test/accessibility/screens_accessibility_test.dart` |
| Class / method | `registerScreenAccessibilityTests`, `expectMeetsAccessibilityGuidelines`, `meetsGuideline(androidTapTargetGuideline)` |
| Explanation | Flutter can check a built screen against accessibility rules: every tappable control at least 48 by 48 dp, every one with a label that a screen reader reads, text with enough contrast. The text scale of the test device can be set to 2.0 to see what 200% font does to the layout. |
| Why it is used here | NFR-15 asks for 48 dp targets, labels and 200% font on every screen, and NFR-17 for Hebrew right to left. One shared helper means each owner adds a screen with one call instead of writing the rules again. |
| How it works in Porta | For each screen the helper opens it in English and in Hebrew, turns semantics on and checks the two guidelines; then it sets the text scale to 2.0, opens the screen again, expects no layout exception (an overflow is one) and scrolls to the primary actions to check they can be tapped. |
| Possible exam question | Why does the test also need a case that must fail, and which one proves the helper is not vacuous? |
