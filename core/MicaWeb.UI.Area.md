# `MicaWeb.UI.Area`
[🔗](https://github.com/eyra/mono/blob/main/mica/lib/mica_web/ui/area.ex#L1)

# `dynamic`

Renders `page/1`, `form/1`, `sheet/1` or `full_page/1` for `type` `:page`,
`:form`, `:sheet` or `:fullpage`. The compiler warns about a literal `type`
outside these values; a runtime value outside them renders nothing.

## Attributes

* `type` (`:atom`) (required) - Must be one of `:page`, `:form`, `:sheet`, or `:fullpage`.
## Slots

* `inner_block` (required)

# `form`

## Attributes

* `class` (`:string`) - Defaults to `""`.
## Slots

* `inner_block` (required)

# `full_bleed`

Cancels the horizontal margin of a parent `Area.page`. Use inside
`Area.page` for elements that should span edge-to-edge — e.g. a
full-bleed `<.line>` below a tabbar, or a banner.

## Attributes

* `class` (`:string`) - Defaults to `""`.
## Slots

* `inner_block` (required)

# `full_page`

## Attributes

* `class` (`:string`) - Defaults to `""`.
## Slots

* `inner_block` (required)

# `page`

The page's outer chrome: owns the horizontal page margins (`mx-6 lg:mx-14`)
and wraps everything on the page that is not full-bleed.

## Attributes

* `class` (`:string`) - Defaults to `""`.
## Slots

* `inner_block` (required)

# `sheet`

## Attributes

* `class` (`:string`) - Defaults to `""`.
## Slots

* `inner_block` (required)

---

*Consult [api-reference.md](api-reference.md) for complete listing*
