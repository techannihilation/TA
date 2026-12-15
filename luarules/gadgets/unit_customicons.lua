--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    ico_customicons.lua
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
-- Assign minimap and strategic icons after Recoil has filled in UnitDefs
-- defaults such as speed.
--------------------------------------------------------------------------------
function gadget:GetInfo()
  return {
    name = "CustomIcons",
    desc = "Sets custom unit icons for TA",
    author = "trepan,BD,TheFatController,Nixtux",
    date = "Jan 8, 2007",
    license = "GNU GPL, v2 or later",
    layer = -100,
    enabled = true --  loaded by default?

  }
end

--------------------------------------------------------------------------------
if gadgetHandler:IsSyncedCode() then return false end
--------------------------------------------------------------------------------
function gadget:Initialize()
  -- Recoil 2026 already loaded these through gamedata/icontypes.lua.
  if Engine.version == "2025.06.05" then
    for name, icon in pairs(VFS.Include("gamedata/unit_icons.lua")) do
      Spring.AddUnitIcon(name, icon.bitmap, icon.size or 1)
    end
  end

  for udid, ud in pairs(UnitDefs) do
    if ud ~= nil then
      if ud.origIconType == nil then
        ud.origIconType = ud.iconType
      end

      -- Wind
      if (ud.name == "armwin") or (ud.name == "corwin") or (ud.name == "tllwin") or (ud.name == "talon_win") or (ud.name == "gok_win") then
        Spring.SetUnitDefIcon(udid, "e.user")

      -- t1.5 wind/tidals
      elseif (ud.name == "armawin") or (ud.name == "talon_tide1") or (ud.name == "talon_win1") or (ud.name == "corawin") or (ud.name == "armatidal") or (ud.name == "coratidal") or (ud.name == "tllatide") or (ud.name == "tllwin1") or (ud.name == "gok_tide1") or (ud.name == "gok_win1") or (ud.name == "rumad_win1") then
        Spring.SetUnitDefIcon(udid, "e1.user")

      -- fighters
      elseif (ud.name == "armfig") or (ud.name == "corveng") or (ud.name == "tllfight") or (ud.name == "armhawk") or (ud.name == "corvamp") or (ud.name == "tlladvfight") or (ud.name == "talon_echelon") or (ud.name == "talon_token") or (ud.name == "gok_sucub") or (ud.name == "gok_angel") then
        Spring.SetUnitDefIcon(udid, "tri-up_fighter.user")

        --t3 fighters
      elseif (ud.name == "armwolf") or (ud.name == "corshrike") or (ud.name == "tllshu") or (ud.name == "talon_hornet") then
        Spring.SetUnitDefIcon(udid, "tri-up_fighter1.user")

      -- Satellite
      elseif (ud.name == "arm_sat_radar") or (ud.name == "arm_sat_mds") or (ud.name == "arm_sat_strike") or (ud.name == "arm_sat_constructor") or (ud.name == "core_sat_constructor") or (ud.name == "talon_sat_constructor") or (ud.name == "talon_skynet") or (ud.name == "core_sat_lander") then
        Spring.SetUnitDefIcon(udid, "satellite.user")

      -- t5 fusions
      elseif (ud.name == "talon_ufus") or (ud.name == "corufus") or (ud.name == "armufus") or (ud.name == "tllufus") or (ud.name == "gok_ufusion") then
        Spring.SetUnitDefIcon(udid, "e6.user")

      -- t4 fusions
      elseif (ud.name == "armefus") or (ud.name == "corefus") or (ud.name == "tllefus") or (ud.name == "talon_efus") or (ud.name == "gok_efusion") or (ud.name == "rumad_efusion") then
        Spring.SetUnitDefIcon(udid, "e5.user")

      -- t3 fusions
      elseif (ud.name == "cfusionplant") or (ud.name == "afusionplant") or (ud.name == "tllmegacoldfus") or (ud.name == "talon_sfus") or (ud.name == "gok_sfusion") or (ud.name == "rumad_sfusion") then
        Spring.SetUnitDefIcon(udid, "e4.user")

      -- t2 fusions
      elseif (ud.name == "cafus") or (ud.name == "aafus") or (ud.name == "tllcoldfus") or (ud.name == "talon_afus") or (ud.name == "rumad_afusion")  then
        Spring.SetUnitDefIcon(udid, "e3.user")

      -- std fusions
      elseif (ud.name == "armfus") or (ud.name == "corfus") or (ud.name == "crnns") or (ud.name == "tllmedfusion") or (ud.name == "armuwfus") or (ud.name == "armuwfus1") or (ud.name == "coruwfus") or (ud.name == "tlluwfusion") or (ud.name == "talon_ckfus") then
        Spring.SetUnitDefIcon(udid, "e2.user")

      --Level 2 nanos
      elseif (ud.name == "armnanotc1") or (ud.name == "cornanotc1") or (ud.name == "tllnanotc1") or (ud.name == "armfnanotc1") or (ud.name == "corfnanotc1") or (ud.name == "tllfnanotc1") or (ud.name == "talon_nanotc1") or (ud.name == "talon_fnanotc1") or (ud.name == "gok_nanotc1") or (ud.name == "rumad_nanotc1") then
        Spring.SetUnitDefIcon(udid, "square_+1.user")
      --Level 3 nanos
      elseif (ud.name == "armnanotc2") or (ud.name == "cornanotc2") or (ud.name == "tllnanotc2") or (ud.name == "armfnanotc2") or (ud.name == "corfnanotc2") or (ud.name == "tllfnanotc2") or (ud.name == "talon_nanotc2") or (ud.name == "talon_fnanotc2") or (ud.name == "gok_nanotc2")  or (ud.name == "rumad_nanotc2") then
        Spring.SetUnitDefIcon(udid, "square_+2.user")
      --Level 4 nanos
      elseif (ud.name == "armnanotc3") or (ud.name == "cornanotc3") or (ud.name == "tllnanotc3") or (ud.name == "armfnanotc3") or (ud.name == "corfnanotc3") or (ud.name == "tllfnanotc3") or (ud.name == "talon_nanotc3") or (ud.name == "talon_fnanotc3") or (ud.name == "gok_nanotc3") or (ud.name == "armnanotc4") or (ud.name == "cornanotc4") or (ud.name == "tllnanotc4") or (ud.name == "talon_nanotc4") or (ud.name == "gok_nanotc4")  or (ud.name == "rumad_nanotc4") then
        Spring.SetUnitDefIcon(udid, "square_+3.user")

      -- Customs units
      elseif ud.name == "tllalbertosaurus" then
          Spring.SetUnitDefIcon(udid, "tllalbertosaurus.user")
          elseif ud.name == "armcybr" then
        Spring.SetUnitDefIcon(udid, "liche.user")
      elseif ud.name == "corlilith" then
        Spring.SetUnitDefIcon(udid, "corlilith.user")
      elseif ud.name == "gok_slanesh" then
        Spring.SetUnitDefIcon(udid, "gok_slanesh.user")
      elseif ud.name == "corpokie" then
        Spring.SetUnitDefIcon(udid, "corpokie.user")
      elseif ud.name == "cormonkeylord" then
        Spring.SetUnitDefIcon(udid, "cormonkeylord.user")
      elseif ud.name == "cormkl" then
        Spring.SetUnitDefIcon(udid, "cormkl.user")
      elseif ud.name == "gok_azaroth" then
        Spring.SetUnitDefIcon(udid, "gok_azaroth.user")
      elseif ud.name == "armmygalo" then
        Spring.SetUnitDefIcon(udid, "armmygalo.user")
      elseif ud.name == "coradamantoise" then
        Spring.SetUnitDefIcon(udid, "coradamantoise.user")
      elseif ud.name == "armorco" then
        Spring.SetUnitDefIcon(udid, "armorco.user")
      elseif ud.name == "corgorg" then
        Spring.SetUnitDefIcon(udid, "corgorg.user")
      elseif ud.name == "armolympus" then
        Spring.SetUnitDefIcon(udid, "armolympus.user")
      elseif ud.name == "armexo" then
        Spring.SetUnitDefIcon(udid, "armexo.user")
      elseif ud.name == "tllsaurus" then
        Spring.SetUnitDefIcon(udid, "tllsaurus.user")
      elseif ud.name == "tllcolossus" then
        Spring.SetUnitDefIcon(udid, "tllcolossus.user")
      elseif ud.name == "corraven1" then
        Spring.SetUnitDefIcon(udid, "corraven1.user")
      elseif ud.name == "tllmcv" then
        Spring.SetUnitDefIcon(udid, "tllmcv.user")
      elseif ud.name == "gok_kadesh" then
        Spring.SetUnitDefIcon(udid, "gok_kadesh.user")
      elseif ud.name == "tll_tyranosaurus" then
        Spring.SetUnitDefIcon(udid, "tll_tyranosaurus.user")
      elseif ud.name == "tll_neobahomet" then
        Spring.SetUnitDefIcon(udid, "tll_neobahomet.user")
      elseif ud.name == "corskrog" then
        Spring.SetUnitDefIcon(udid, "corskrog.user")
      elseif ud.name == "gok_darkarchonte" then
        Spring.SetUnitDefIcon(udid, "gok_darkarchonte.user")
      elseif ud.name == "gok_darkdeus" then
        Spring.SetUnitDefIcon(udid, "gok_darkdeus.user")
      elseif ud.name == "gok_cut1" then
        Spring.SetUnitDefIcon(udid, "gok_cut1.user")
      elseif ud.name == "armmcv1" then
        Spring.SetUnitDefIcon(udid, "armmcv1.user")
      elseif ud.name == "corhflag" then
        Spring.SetUnitDefIcon(udid, "corhflag.user")
      elseif ud.name == "gok_satan" then
        Spring.SetUnitDefIcon(udid, "gok_satan.user")
      elseif ud.name == "talon_repentance" then
        Spring.SetUnitDefIcon(udid, "talon_repentance.user")
      elseif (ud.name == "talon_silver") or (ud.name == "talon_silver1") then
        Spring.SetUnitDefIcon(udid, "talon_silver.user")
      elseif ud.name == "talon_grenat" then
        Spring.SetUnitDefIcon(udid, "talon_grenat.user")
      elseif ud.name == "corkrog" then
        Spring.SetUnitDefIcon(udid, "krogoth.user")
      elseif ud.name == "rumad_mongol" then
        Spring.SetUnitDefIcon(udid, "rumad_mongol.user")
      elseif ud.name == "rumad_hellion" then
        Spring.SetUnitDefIcon(udid, "rumad_hellion.user")
      elseif ud.name == "rumad_oasis" then
        Spring.SetUnitDefIcon(udid, "rumad_oasis.user")
      elseif ud.name == "rumad_mcv1" then
        Spring.SetUnitDefIcon(udid, "rumad_mcv1.user")
      elseif ud.name == "rumad_mcv2" then
        Spring.SetUnitDefIcon(udid, "rumad_mcv2.user")
      elseif ud.name == "talon_cerberus" then
        Spring.SetUnitDefIcon(udid, "talon_cerberus.user")

      --Commanders
      elseif (ud.name == "armcom") or (ud.name == "armcom1") or (ud.name == "armcom2") or (ud.name == "armcom3") then
        Spring.SetUnitDefIcon(udid, "armcom.user")
      elseif (ud.name == "corcom") or (ud.name == "corcom1") or (ud.name == "corcom2") or (ud.name == "corcom3") then
        Spring.SetUnitDefIcon(udid, "corcom.user")
      elseif (ud.name == "tllcom") or (ud.name == "tllcom1") or (ud.name == "tllcom2") or (ud.name == "tllcom3") then
        Spring.SetUnitDefIcon(udid, "tllcom.user")
      elseif (ud.name == "talon_com") or (ud.name == "talon_com1") or (ud.name == "talon_com2") or (ud.name == "talon_com3") then
        Spring.SetUnitDefIcon(udid, "talon_com.user")
      elseif (ud.name == "gok_com") or (ud.name == "gok_com1") or (ud.name == "gok_com2") or (ud.name == "gok_com3") then
        Spring.SetUnitDefIcon(udid, "gok_com.user")
      elseif (ud.name == "rumad_king") or (ud.name == "rumad_king1") or (ud.name == "rumad_king2") or (ud.name == "rumad_king3") then
        Spring.SetUnitDefIcon(udid, "rumad_king.user")
      elseif (ud.name == "rumad_com") or (ud.name == "rumad_com1") or (ud.name == "rumad_com2") or (ud.name == "rumad_com3") then
        Spring.SetUnitDefIcon(udid, "rumad_com.user")

      --Medium mech
      elseif (ud.name == "armbanth") or (ud.name == "armgor") or (ud.name == "talon_talos") then
        Spring.SetUnitDefIcon(udid, "small_mech.user")

      --Heavy mech
      elseif (ud.name == "armorco") or (ud.name == "armraptor") or (ud.name == "gok_archon") then
        Spring.SetUnitDefIcon(udid, "med_mech.user")

      elseif ud.name == "talon_annubis" then
        Spring.SetUnitDefIcon(udid, "talon_annubis.user")

      elseif ud.name == "armkrypto" then
        Spring.SetUnitDefIcon(udid, "armkrypto.user")

      elseif ud.name == "talon_mythril" then
        Spring.SetUnitDefIcon(udid, "talon_mythril.user")

      elseif ud.name == "talon_scorpion" then
        Spring.SetUnitDefIcon(udid, "talon_scorpion.user")

      elseif ud.name == "armpraet" then
        Spring.SetUnitDefIcon(udid, "armpraet.user")

      --T5 Destroyers
      elseif (ud.name == "armhope") or (ud.name == "cordust") or (ud.name == "corvaliant") or (ud.name == "tllbarbarus") or (ud.name == "talon_gold") then
        Spring.SetUnitDefIcon(udid, "t5ships.user")

      --T5 Crusers
      elseif (ud.name == "arm_broadside") or (ud.name == "cdevastator") or (ud.name == "tllzeppelin") or (ud.name == "tllzeppelin1") or (ud.name == "gok_apocalypse") or (ud.name == "rumad_jafa") or (ud.name == "rumad_lago") then
        Spring.SetUnitDefIcon(udid, "t5bigships.user")

      --T6 Crusers
      elseif (ud.name == "armarch") or (ud.name == "talon_independence") or (ud.name == "gok_squid") or (ud.name == "core_core") then
        Spring.SetUnitDefIcon(udid, "t6ships.user")

      -- T2 Battleships
      elseif (ud.name == "corbats") or (ud.name == "armbats") or (ud.name == "tllviking") or (ud.name == "talon_imperator") or (ud.name == "gok_bats") then
        Spring.SetUnitDefIcon(udid, "bships.user")

      --T3 Battleships
      elseif (ud.name == "corblackhy") or (ud.name == "cortyrnt") or (ud.name == "aseadragon") or (ud.name == "armtrmph") or (ud.name == "armbc") or (ud.name == "tllcaps") or (ud.name == "talon_dread") or (ud.name == "talon_fcar") or (ud.name == "gok_valefor")  then
        Spring.SetUnitDefIcon(udid, "bsships.user")

      --T4 Battleships
      elseif (ud.name == "talon_paladium") or (ud.name == "corurbanus") or (ud.name == "armcentrum") or (ud.name == "tllpliosaurus") then
        Spring.SetUnitDefIcon(udid, "flagship.user")

      -- Factories
      elseif ud.isFactory then
        Spring.SetUnitDefIcon(udid, "square_x_factory.user")

      -- Builders
      elseif ud.isBuilder then
        if (ud.speed > 0) and ud.canMove then
          Spring.SetUnitDefIcon(udid, "cross.user") -- mobile
        else
          Spring.SetUnitDefIcon(udid, "square_+.user") -- immobile
        end

      -- Nuke / Antinuke ( stockpile weapon anyway )
      elseif ud.stockpileWeaponDef ~= nil then
        Spring.SetUnitDefIcon(udid, "nuke.user")

      -- Aircraft
      elseif ud.canFly then
        Spring.SetUnitDefIcon(udid, "tri-up.user")

      -- Immobile shields
      elseif (ud.speed <= 0) and ud.shieldWeaponDef then
        Spring.SetUnitDefIcon(udid, "hemi-up.user")

      -- Metal extractors and makers
      elseif ((ud.extractsMetal > 0) or (ud.makesMetal > 0)) or (ud.name == "armmakr") or (ud.name == "armfmkr") or (ud.name == "ametalmakerlvl1") or (ud.name == "armamaker") or (ud.name == "armmmkr") or (ud.name == "armuwmmm") or (ud.name == "ametalmakerlvl2") or (ud.name == "ametalmakerlvl3") or (ud.name == "cormakr") or (ud.name == "corfmkr") or (ud.name == "cmetalmakerlvl1") or (ud.name == "coramaker") or (ud.name == "cormmkr") or (ud.name == "coruwmmm") or (ud.name == "cmetalmakerlvl2") or (ud.name == "tllmm") or (ud.name == "tlluwconv") or (ud.name == "tllammaker") or (ud.name == "tllwmmohoconv") then
        Spring.SetUnitDefIcon(udid, "m.user")

      -- Energy generators
      elseif (ud.totalEnergyOut > 10) and (ud.speed <= 0) then
        Spring.SetUnitDefIcon(udid, "e.user")

      -- Transports
      elseif ud.isTransport then
        Spring.SetUnitDefIcon(udid, "diamond.user")

      -- Submarines
      elseif (ud.minWaterDepth > 0) and (ud.speed > 0) and (ud.waterline > 10) then
        Spring.SetUnitDefIcon(udid, "tri-down.user")

      -- Ships
      elseif (ud.minWaterDepth > 0) and (ud.speed > 0) then
        Spring.SetUnitDefIcon(udid, "hemi-down.user")

      -- Sensors
      elseif ((ud.radarRadius > 1) or (ud.sonarRadius > 1) or (ud.seismicRadius > 1)) and (ud.speed <= 0) and (#ud.weapons <= 0) then
        Spring.SetUnitDefIcon(udid, "hourglass-side.user")

      -- Jammers
      elseif ((ud.jammerRadius > 1) or (ud.sonarJamRadius > 1)) and (ud.speed <= 0) then
        Spring.SetUnitDefIcon(udid, "hourglass.user")

      --Dragon teeth
      elseif (ud.name == "cordrag") or (ud.name == "corfdrag") or (ud.name == "corfort") or (ud.name == "coredrag")
      or (ud.name == "armdrag") or (ud.name == "armfdrag") or (ud.name == "armfort") or (ud.name == "armedrag")
      or (ud.name == "gok_drag") or (ud.name == "gok_fdrag") or (ud.name == "gok_fort") or (ud.name == "talon_edrag")
      or (ud.name == "talon_drag") or (ud.name == "talon_fdrag") or (ud.name == "talon_fort") or (ud.name == "gok_edrag")
      or (ud.name == "rumad_drag") or (ud.name == "rumad_fdrag") or (ud.name == "rumad_fort") or (ud.name == "rumad_edrag")
      or (ud.name == "tlldtns") or (ud.name == "tlladt") or (ud.name == "tlldt") or (ud.name == "tlledrag") then
        Spring.SetUnitDefIcon(udid, "blank.user")

      -- Defenders and other buildings
      elseif ud.isBuilding or (ud.speed <= 0) then
        if not ud.weaponCount then
          ud.weaponCount = 0
        end
        if #ud.weapons <= 0 then
          Spring.SetUnitDefIcon(udid, "square.user")
        else
          if ud.weapons[1].onlyTargets["vtol"] then
            Spring.SetUnitDefIcon(udid, "slash.user")
          else
            Spring.SetUnitDefIcon(udid, "x.user")
          end
        end
      end

    end
  end

  -- Shrink scouts
  Spring.SetUnitDefIcon(UnitDefNames["corfav"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["armfav"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["corpunk"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["armflea"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["tllbug"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["tllgladius"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["gok_cut"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["gok_negator"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["gok_hellbiker"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["talon_infantry"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["talon_rebel"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["talon_mercenary"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["talon_sniper"].id, "tiny-sphere.user")
  Spring.SetUnitDefIcon(UnitDefNames["talon_topaz"].id, "tiny-sphere.user")
end

local function IsUnitProducedByAnyFactoryFromList(factories, unitDefId)
  if factories and unitDefId then
    for _, factory in pairs(factories) do
      local buildOptions = UnitDefNames[factory].buildOptions

      if buildOptions then
        for _, buildOption in pairs(buildOptions) do
          if unitDefId == buildOption then return true end
        end
      end
    end
  end

  return false
end
--------------------------------------------------------------------------------
