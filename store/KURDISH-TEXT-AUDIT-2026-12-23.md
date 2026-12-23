# Kurdish text audit — 23 December 2026

Scope: `assets/data/{quiz,album,history,pictures,levels}.json` and UI strings in `lib/`.

## Findings

- Quiz: 597 questions. No empty strings, no `TODO`/`Lorem`/`placeholder`/`XXX`
  text, no Latin script in Kurdish question text, no duplicated option sets.
- The repeated question «ئەم وێنەیە چییە؟» (24×) is intentional: each instance
  shows a different picture (`pic` 0–23) with different options.
- «ڕۆژباش» is glossed correctly: ku «بەیانی باش», ar «صباح الخير»,
  en "Good morning / good day" (not "Good evening").
- Arabic-script letters ي / ك / ة inside Kurdish quiz entries occur only in
  the Arabic-translation questions («…بە عەرەبی چییە؟»), where the options are
  Arabic words by design. Album text has none.
- Album: 266 cards, no empty name/text. History: 20 articles, no empty fields.
- UI strings: the only `…` occurrences are legitimate (search hint
  «گەڕان بە ناو…», feedback hint, loading indicator, "thinking…" in dama).
- `image_credits.json`: 32 empty `licence_url` values are for original/CC0
  artwork with no source URL; 5 entries mention "placeholder" artwork for
  missing cultural categories (known, illustrated in-app).

## Caveat

This is a structural audit, not a native-speaker review. Dialect/orthography
verification by a native Sorani speaker is still recommended before release.
