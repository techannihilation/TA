----------------------------------------------------------------------------
-- GROUNDFLASHES -----------------------------------------------------------
----------------------------------------------------------------------------
groundFlashBlue = {
  life       = 20,
  size       = 100,
  texture    = "bitmaps/GPL/Lups/groundflash.png",
  colormap   = { {0.5, 0.5, 1.0, 0.3},{0.5, 0.5, 1.0, 0.4},{0.5, 0.5, 1.0, 0.4},{0.5, 0.5, 1.0, 0.3}, },
  repeatEffect = true,
  noIconDraw = true,
  priority   = 4,
}

groundFlashBigBlue = {
  life       = 50,
  size       = 160,
  texture    = "bitmaps/GPL/Lups/groundflash.png",
  colormap   = { {0.5, 0.5, 1.0, 0.3},{0.5, 0.5, 1.0, 0.4},{0.5, 0.5, 1.0, 0.4},{0.5, 0.5, 1.0, 0.3}, },
  repeatEffect = true,
  noIconDraw = true,
  priority   = 4,
}

groundFlashCorestor = {
  life       = 50,
  size       = 80,
  texture    = "bitmaps/GPL/Lups/gf_corestor.png",
  colormap   = { {0.9, 0.9, 0.0, 0.15},{0.9, 0.9, 0.0, 0.20},{0.9, 0.9, 0.0, 0.20},{0.9, 0.9, 0.0, 0.15}, },
  repeatEffect = true,
  noIconDraw = true,
  priority = 2,
}

groundFlashArmestor = {
  life       = 50,
  size       = 80,
  texture    = "bitmaps/GPL/Lups/gf_armestor.png",
  colormap   = { {0.9, 0.9, 0.0, 0.2},{0.9, 0.9, 0.0, 0.3},{0.9, 0.9, 0.0, 0.3},{0.9, 0.9, 0.0, 0.2}, },
  repeatEffect = true,
  noIconDraw = true,
  priority = 2,
}

groundFlashCorses = {
  life       = 50,
  size       = 120,
  texture    = "bitmaps/GPL/Lups/gf_corestor.png",
  colormap   = { {0.9, 0.9, 0.0, 0.15},{0.9, 0.9, 0.0, 0.20},{0.9, 0.9, 0.0, 0.20},{0.9, 0.9, 0.0, 0.15}, },
  repeatEffect = true,
  noIconDraw = true,
  priority = 2,
}
groundFlashArmses = {
  life       = 50,
  size       = 120,
  texture    = "bitmaps/GPL/Lups/gf_armestor.png",
  colormap   = { {0.9, 0.9, 0.0, 0.2},{0.9, 0.9, 0.0, 0.3},{0.9, 0.9, 0.0, 0.3},{0.9, 0.9, 0.0, 0.2}, },
  repeatEffect = true,
  noIconDraw = true,
  priority = 2,
}
groundFlashJuno = {
  life       = 50,
  size       = 80,
  texture    = "bitmaps/GPL/Lups/groundflash.png",
  colormap   = { {0.55,0.55,0.9, 0.1}, {0.55,0.55,0.9, 0.12},{0.55,0.55,0.9, 0.12},{0.55,0.55,0.9, 0.1}, },
  repeatEffect = true,
  noIconDraw = true,
  priority = 2,
}
----------------------------------------------------------------------------
-- Lights ------------------------------------------------------------------
----------------------------------------------------------------------------

cmetelmakerlvl3Effect = {
  life       = math.huge,
  pos        = {0,120,0},
  size       = 90,
  sizeSpread = 10,
  colormap   = { {0.3, 0.3, 0.8, 0.01} },
  onActive   = true,
  texture    = 'bitmaps/flare.TGA',
  }

----------------------------------------------------------------------------
-- SHEILDS------------------------------------------------------------------
----------------------------------------------------------------------------

corshieldgenShieldSphere = {
  layer=-30,
  life=20,
  piece="shield_pos",
  size=14,
  colormap1 = { {0,0.65,0, 0.80},{0,0.75,0, 0.8},{0,0.65,0, 0.8},{0,0.75,0, 0.80} },
  colormap2 = { {0.89, 0.99, 0, 0.20},{0.99, 0.89, 0, 0.20},{0.89, 0.99, 0, 0.20},{0.99, 0.89, 0, 0.20} },
  repeatEffect=true
}

corcrabSphere = {
  layer=-30,
  life=20,
  piece="dome",
  size=11,
  colormap1 = { {0,0.65,0, 0.80},{0,0.75,0, 0.8},{0,0.65,0, 0.8},{0,0.75,0, 0.80} },
  colormap2 = { {0.89, 0.99, 0, 0.20},{0.99, 0.89, 0, 0.20},{0.89, 0.99, 0, 0.20},{0.99, 0.89, 0, 0.20} },
  repeatEffect=true
}

plasmaball_fusion = {
  speed        = 0,
  speedSpread  = 0,
  layer        = -36,
  life         = 60,
  lifeSpread   = 30,
  partpos      = "0,0,0",
  rotSpeed     = 0.2,
  rotFactor    = 1.0,
  rotFactorSpread = -2.0,
  rotairdrag   = 0.99,
  rotSpread    = 360,
  sizeExp      = -2,
  sizeSpread   = -10,
  sizeGrowth   = -1,
  emitVector   = {0,0,0},
  emitRotSpread = 360,
  texture      = 'bitmaps/techa_artwork/lightningball.png',
  repeatEffect = true,
  noIconDraw = true,
  priority   = 2,
  }

-- TALON
sunlight_fusion = {
  speed        = 0,
  speedSpread  = 0,
  layer        = 5,
  life         = 120,
  lifeSpread   = 30,
  partpos      = "0,0,0",
  rotSpeed     = 0.1,
  rotFactor    = 0.5,
  rotFactorSpread = -2.0,
  rotairdrag   = 0.99,
  rotSpread    = 360,
  sizeExp      = 0.15,
  sizeSpread   = 0.15,
  sizeGrowth   = 0.5,
  emitVector   = {0,0,0},
  emitRotSpread = 360,
  texture      = 'bitmaps/techa_artwork/sunlight1.png',
  repeatEffect = true,
  noIconDraw = true,
  priority   = 2,
  }

sunlight_gen = {
  speed        = 0,
  speedSpread  = 0,
  layer        = 5,
  life         = 120,
  lifeSpread   = 30,
  partpos      = "0,0,0",
  rotSpeed     = 0.1,
  rotFactor    = 0.5,
  rotFactorSpread = -2.0,
  rotairdrag   = 0.99,
  rotSpread    = 360,
  sizeExp      = 0.15,
  sizeSpread   = 0.15,
  sizeGrowth   = 0.5,
  emitVector   = {0,0,0},
  emitRotSpread = 360,
  texture      = 'bitmaps/techa_artwork/sunlight1.png',
  repeatEffect = true,
  noIconDraw = true,
  priority   = 2,
  }
  goklight_gen = {
      speed        = 0.3,
      speedSpread  = 2.5,
      emitRotSpread  = 32,
      life         = 24,
      lifeSpread   = 20,
      partpos      = "0,0,0",
      rotSpeed     = 0.0,
      rotFactor    = 0.0,
      rotFactorSpread = 0.0,
      rotairdrag   = 0.0,
      rotSpread    = 360,
      size         = 2,
      rotExp       = 1,
      sizeExp      = 1,
      sizeSpread   = 3.2,
      sizeGrowth   = 0.4,
      emitVector   = {0,0,0},
      emitRotSpread = 20,
      texture      = 'bitmaps/techa_artwork/goklightning.png',
      repeatEffect = true,
      noIconDraw = false,
      priority   = 2,
    }
    goklight_fusion = {
        speed        = 0.3,
        speedSpread  = 2.5,
        emitRotSpread  = 32,
        life         = 24,
        lifeSpread   = 20,
        partpos      = "0,0,0",
        rotSpeed     = 0.0,
        rotFactor    = 0.0,
        rotFactorSpread = 0.0,
        rotairdrag   = 0.0,
        rotSpread    = 360,
        size         = 2.5,
        rotExp       = 1,
        sizeExp      = 1.5,
        sizeSpread   = 3.2,
        sizeGrowth   = 1,
        emitVector   = {0,0,0},
        emitRotSpread = 20,
        texture      = 'bitmaps/techa_artwork/goklightning.png',
        repeatEffect = true,
        noIconDraw = false,
        priority   = 2,
    }
    goklight_advfusion = {
          speed        = 0.3,
          speedSpread  = 3.5,
          emitRotSpread  = 32,
          life         = 28,
          lifeSpread   = 30,
          partpos      = "0,0,0",
          rotSpeed     = 0.0,
          rotFactor    = 0.0,
          rotFactorSpread = 0.0,
          rotairdrag   = 0.0,
          rotSpread    = 360,
          size         = 3,
          rotExp       = 1,
          sizeExp      = 2,
          sizeSpread   = 3.2,
          sizeGrowth   = 2,
          emitVector   = {0,0,0},
          emitRotSpread = 20,
          texture      = 'bitmaps/techa_artwork/goklightning.png',
          repeatEffect = true,
          noIconDraw = false,
          priority   = 2,
    }


----------------------------------------------------------------------------
-- Other -------------------------------------------------------------------
----------------------------------------------------------------------------
junoShieldSphere = {
  priority=2,
  layer=-35,
  life=20,
  pos = {0,76,0},
  size=13,
  colormap1 = { {0.55,0.55,0.9, 0.8},{0.55,0.55,0.9, 0.8},{0.55,0.55,0.9, 0.8},{0.55,0.55,0.9, 0.8} },
  colormap2 = { {0, 0, 0, 1},{0, 0, 0, 1},{0, 0, 0, 1},{0, 0, 0, 1} },
  repeatEffect=true
}

tlljunoShieldSphere = {
  priority=2,
  layer=-35,
  life=20,
  pos = {0,60,0},
  size=10,
  colormap1 = { {0.55,0.55,0.9, 0.8},{0.55,0.55,0.9, 0.8},{0.55,0.55,0.9, 0.8},{0.55,0.55,0.9, 0.8} },
  colormap2 = { {0, 0, 0, 1},{0, 0, 0, 1},{0, 0, 0, 1},{0, 0, 0, 1} },
  repeatEffect=true
}

sparks = {
  speed        = 0,
  speedSpread  = 0,
  life         = 90,
  lifeSpread   = 10,
  partpos      = "x,0,0 | if(rand()*2>1) then x=0 else x=20 end",
  colormap     = { {0.8, 0.8, 0.8, 0.01}, {0, 0, 0, 0.0}, {0, 0, 0, 0.0}, {0, 0, 0, 0.0}, {0, 0, 0, 0.0}, {0, 0, 0, 0.0}, {0, 0, 0, 0.0}, {0, 0, 0, 0.0}, },
  rotSpeed     = 0.1,
  rotFactor    = 1.0,
  rotFactorSpread = -2.0,
  rotairdrag   = 0.99,
  rotSpread    = 360,
  size         = 10,
  sizeSpread   = 12,
  sizeGrowth   = 0.4,
  emitVector   = {0,0,0},
  emitRotSpread = 70,
  texture      = 'bitmaps/PD/Lightningball.TGA',
  count        = 6,
  repeatEffect = true,
  noIconDraw = true,
  priority   = 3,
  }
