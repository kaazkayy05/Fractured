# Fractured: Canal Crossing

Install Git LFS before cloning, or run `git lfs pull` in an existing clone. Open `playtest/project.godot` in Godot 4.7.2, allow both cities to import, and press F5.

Begin at the Nova transit station. Follow the diamond to each objective. The label shows which reality you need; switch to it before pressing E near the marker. Cross to Veyra to collect the echo, then return to the fracture. Use WASD and the mouse to move and look, Shift to sprint, Space to jump, E to interact, and R to recover at your checkpoint.

Hali's mechanics are integrated into the crossing: Q or Shift+Q switches realities, left click attacks glowing fracture targets to earn energy, and F spends 40 energy on a Fracture Burst that hits nearby targets within 4 meters. The HUD shows energy, instability, and ability cooldowns. Use the objective's reality label to know when to switch. If a destination has no safe floor, the shift is cancelled instead of dropping you; R returns you to the checkpoint.

The Godot project includes the two city meshes and their collision geometry. The editable Nova station blockout and Blender production scripts are in `interiors/`.
