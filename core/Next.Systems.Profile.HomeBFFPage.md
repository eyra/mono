# `Next.Systems.Profile.HomeBFFPage`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/profile/home_bff_page.ex#L1)

The app's Home in Next, built from the user's profiles. It replaces Mica's
(`Systems.Home.BFFPage`), which mirrors the web Home; the web Home is unchanged.

From top to bottom: the hero, the link of each profile that has one (such as the
LISS panel page), Welkom, and the questionnaires of every profile under "Contribute
to research", or a line and an illustration when there are none. A user without a
profile gets a notice that the app is only for the LISS panel for now, under the hero.

Each profile is a `Next.Systems.Profile.Kind`; its part is its `home_part/1`, in
`Profile.Public.kinds/0` order. A questionnaire two profiles both list shows once.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
