---
name: add-provider
description: "Add a new film catalogue (provider, source, site) to Kinolet beside Kinogo and HDRezka, or repair one whose site changed. Use when asked to add or fix a provider."
---

# Adding a catalogue

Read the `kinolet-code` skill first. The examples are `app/lib/core/providers/kinogo_provider.dart` and `rezka_provider.dart`.

## 1. Look at the site

Open by hand, a few pages only: the home page, a section and its second page, a search, a film, a series. Write down the addresses, the page's elements and how the video is given. Stop and say so when the site needs a payment, a sign-in or a bot check to play: these are not gotten around.

## 2. The catalogue

1. `app/lib/core/providers/<id>_provider.dart`: a `SiteProvider` with `id`, `base`, `rows`, `groups`, `search`, `suggestions`, `parse`. Override `category` when the second page's address is not `page/2/`.
2. `parse` returns `PageData`: cards without repeats, `next`, and `detail` on a title's page. Accept links of the site's own origin only. A missing element gives an empty field, never an exception.
3. Add it to `SiteProvider.all` in `site_provider.dart`, and to the list in `settings_screen.dart` (search for `SiteProvider.rezka`).
4. Never change an `id` later: saved settings and cache keys have it. Kinogo stays the default.

## 3. The video

- A player the app knows already (`enum Provider` in `models.dart`): give its `PlayerTab` in `detail.players`. Nothing else is needed.
- A new one: add it to `enum Provider`, to `StreamResolver.loader` and `StreamResolver.catalogue` in `streams.dart`, then follow every place that `grep -rn "Provider.rezka" app/lib` finds. `rezka_playback.dart` is the example.
- A title plays from its own catalogue, in the built-in player: voices, quality, subtitles, seasons.

## 4. Requests

All of them go through `SiteClient` in `site.dart`. Look for `Premium.isRezka` there: a site that refuses many requests at once needs a queue like `RezkaGate`.

## 5. Tests

In `app/test/site_provider_test.dart`, with short pieces of HTML in the test itself, no network: the addresses, the search's encoding, cards, a foreign link refused, the next page, a film, a series. Then `tool/release.sh check`, and one look at the running app.

Say in the end: what plays, what does not, what was not tried on a real TV.
