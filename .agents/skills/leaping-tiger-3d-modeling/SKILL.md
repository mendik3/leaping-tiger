---
name: leaping-tiger-3d-modeling
description: Build and verify stylized 3D props, projectile models, and surface materials that fit Leaping Tiger. Use for gameplay-scale meshes and their motion in Godot.
---

# Leaping Tiger 3D modeling

- Start from the fighter's character-select element and the closest prop or weapon in the game. Compare palettes and finish under the actual arena lighting. Choose a silhouette readable from the match camera before adding trim, trails, or emissive details.
- Inspect `scripts/client/model_kit.gd` for the established scale, materials, and mesh helpers. Use a shaped `ArrayMesh` where a recognizable profile needs a custom shape. Keep large volumes legible and put accents where they clarify form, motion, or material.
- For charge projectiles, retain the root, direction, scale, and snapshot conventions in `scripts/client/charge_projectile_fx.gd`. Animate the model locally so a Parry reversal changes heading without restarting the motion. Share meshes and materials across shots of the same kind.
- Check silhouettes at match size from the normal camera, including both travel directions. Use moving previews for banking, swimming, or spinning forms. Watch a cast, reversal, and impact in motion and compare the result against the quiet and bright arenas.
