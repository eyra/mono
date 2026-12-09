# `Next.Systems.Liss.HomeBFFPage`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/liss/home_bff_page.ex#L1)

The app's Home in Next, built from the user's profiles. It replaces Mica's
(`Systems.Home.BFFPage`), which mirrors the web Home; the web Home is unchanged.

- With `liss`: the hero with a link to the LISS panel page, Welkom, and the
  questionnaires to start, or a line and an illustration when there are none.
- Without a profile: the hero, a notice that the app is only for the LISS panel for
  now, Welkom, and the line and illustration.

Each profile the user has adds a part: its link under the hero and its
questionnaires under "Contribute to research". A second profile is one more entry
in `parts/1`.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
