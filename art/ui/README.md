# Interface art

Everything in this folder is original artwork made for Campus Circuit.

- `campus-item-icons.png` is the item icon atlas the HUD's item slot and the menus cut up. Its layered sources are in `source/`.
- `retro-item-icons.png` and `retro-panel-grain.png` dress the Retro Arcade graphics preset.
- `campus-item-icons-alt.png` and `retro-item-icons-alt.png` are the same two icon atlases with icons for the campus alternate props in the cells of the items they replace. `art/items/README.md` describes the alternates and how to regenerate both pairs.
- `driver-portraits.png` holds one head-and-shoulders portrait per racer in five columns of 256-pixel cells, in roster order. `ui/driver_portraits.gd` cuts it up for the menus and the race interface. Every portrait stays six pixels clear of its cell's edges so mipmaps don't bleed neighbours together, and cells past the last racer stay transparent.

## Regenerating the driver portraits

The portraits are renders of the race models, so rerun the renderer after changing a driver model, a kart's cockpit or the roster. It needs a GPU renderer, so run it without `--headless`:

```sh
godot --path . --script tools/render_driver_portraits.gd
```

Pass `-- --out=res://build/portraits.png --only=7,12` to preview a few drivers before overwriting the atlas. Reimport the project after writing a new atlas, then run `godot --headless --path . --script tests/driver_portraits.gd`.
