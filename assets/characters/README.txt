Optional character art assets (.glb) belong in this folder.
The game remains runnable with its procedural fallback character visuals when this folder is empty.

Drop-in guide (used automatically by entities/character_model.gd):
- Expected filenames: elf.glb, viking.glb, armored-knight.glb, witch.glb, queen.glb, wizard.glb, dwarf.glb, child.glb
- Rigged Skeleton3D + AnimationPlayer clips (idle, walk, run) facing +Z in glTF (CharacterModel rotates +PI to -Z).
- Expected bone names (see CharacterModel.ASSET_BONES):
  Hips, Spine, Spine01, Spine02, neck, Head,
  LeftShoulder, LeftArm, LeftForeArm, LeftHand,
  RightShoulder, RightArm, RightForeArm, RightHand,
  LeftUpLeg, LeftLeg, LeftFoot, RightUpLeg, RightLeg, RightFoot
- For a Soulframe look: layer weathered linen/wool cloaks, leather straps, tarnished bronze/iron trim,
  and subtle PBR normal/roughness maps (roughness ~0.75-0.95 for cloth, ~0.45-0.65 for leather).
