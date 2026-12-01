# Blastlux FX

Campus Circuit uses the puff shader, shader helpers, and quad mesh generator from the MIT-licensed Blastlux FX library by gennai. The bundled version is pinned to commit `15b8e21925841b10fa3e19aab99fff1038c1486b`. [Source](https://github.com/kai777123/godot-4-free-vfx/tree/15b8e21925841b10fa3e19aab99fff1038c1486b/explosion/addons/blastlux_fx)

The game drives the puff shader from each blast's age. The shader computes its billboards in mesh-local coordinates so the game's world-space placement, depth sorting, and split-screen cameras work together. The quads have extra padding for the warped silhouette to fade. The original license is bundled alongside the shaders.
