-- Basic uses the native projectiles. Add short ribbons (up to 8 samples)
-- on Low and longer trails on Standard. High uses the same trails.
local lups_effects = {

  --GAUSS RUMAD
  rumad_bliz_rumad_gauss = {
    {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_rottweiler_rumad_gauss = {
    {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_vergenten_rumad_gauss = {
    {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_garuda_rumad_gauss = {
    {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_king_rumad_gauss = {
     {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_pt_rumad_gauss = {
     {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_hareng_rumad_gauss = {
     {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_macross_rumad_gauss = {
     {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_zorga_rumad_gauss = {
     {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_sahara_rumad_gauss = {
     {class = "Ribbon", options={width=1, size=3, color={0.9,0.9,0.9,1},priority=2},},
  },


  --PLASMA RUMAD
  rumad_templar_rumad_plasma = {
    {class = "Ribbon", options={width=1.5, size=8, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_artybot_rumad_plasma = {
    {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_hplasma_rumad_plasma = {
    {class = "Ribbon", options={width=1.5, size=10, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_osiris_rumad_plasma = {
    {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_destroyer_rumad_plasma = {
    {class = "Ribbon", options={width=1.5, size=10, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_triton_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_overlord_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mcv_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mcv1_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mcv2_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mlrpt_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mklrpt_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_lrpt_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_lrpt1_rumad_plasma = {
     {class = "Ribbon", options={width=3, size=14, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mongol_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_antarion_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_mortor_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_lightartybot_rumad_plasma = {
    {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_hellion_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_hellion_rumad_plasmax4 = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_gala_rumad_plasma = {
     {class = "Ribbon", options={width=3, size=18, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_jafa_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_lago_rumad_plasma = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_rainfire_rumad_mortar = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_rainfire2_rumad_mortar = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },
  rumad_rainfire1_rumad_mortar = {
     {class = "Ribbon", options={width=3, size=18, color={0.9,0.9,0.9,1},priority=3},},
  },


  --BOMB RUMAD
  rumad_bomber_lvl1_rumad_bomb = {
     {class = "Ribbon", options={width=1.5, size=6, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_bomber_lvl2_rumad_bomb = {
     {class = "Ribbon", options={width=1.5, size=6, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_bomber_lvl3_rumad_bomb = {
     {class = "Ribbon", options={width=1.5, size=6, color={0.9,0.9,0.9,1},priority=2},},
  },
  rumad_overlord_rumad_bomb = {
     {class = "Ribbon", options={width=2, size=12, color={0.9,0.9,0.9,1},priority=3},},
  },

}
local projectile_effects = {}

for weaponName, data in pairs(lups_effects) do
  local weaponDef = WeaponDefNames[weaponName] or {}
  local weaponID = weaponDef.id
  if weaponID then
    projectile_effects[weaponID] = data
  end
end

return projectile_effects
