-- Model-local emitters shared by the halo and dynamic lighting passes.
local cyanGlow = {0.16, 0.88, 1.0}
local blueGlow = {0.30, 0.46, 1.0}
local amberGlow = {1.0, 0.48, 0.14}
local violetGlow = {0.38, 0.20, 0.66}

local talon_ufusGlow = {0.050032, 0.508376, 0.7155}
local aafusGlow = {0.62, 0.648, 0}
local afusionplantGlow = {0.62, 0.656, 0}
local armefusGlow = {0.7502, 0.78408, 0.0726}
local armufusGlow = {1.0509, 0.678, 0}

return {
  talon_gen = {
    {color=cyanGlow, pos={0,28,0}, size=9},
  },
  talon_ckfus = {
    {color=cyanGlow, pos={0,40,6}, size=16},
  },
  talon_uwfus = {
    {color=cyanGlow, pos={0,60,6}, size=12},
  },
  talon_uwefus = {
    {color=cyanGlow, pos={0,60,6}, size=12},
  },
  talon_afus = {
    {color=cyanGlow, pos={0,55,10}, size=20},
  },
  talon_sfus = {
    {color=cyanGlow, pos={0,55,10}, size=18},
  },
  talon_efus = {
    {color=cyanGlow, pos={0,60,0}, size=35},
  },
  talon_ufus = {
    {color=talon_ufusGlow, pos={0,240,0}, size=104},
    {color=talon_ufusGlow, pos={0,105,135}, size=52},
    {color=talon_ufusGlow, pos={105,105,-60}, size=52},
    {color=talon_ufusGlow, pos={-105,105,-60}, size=52},
  },
  portal = {
    onActive = true,
    {color={0.486, 0.7452, 2.754}, pos={0,0,-55}, piece="teleport3", size=50},
  },
  cafus = {
    {color=blueGlow, pos={0,58.9,-4.5}, size=24.5},
  },
  corgen = {
    {color=blueGlow, pos={0,25,0}, size=10},
  },
  corfus = {
    {color=blueGlow, pos={0,50,-5}, size=25},
  },
  crnns = {
    {color=blueGlow, pos={-9,26.9,0}, size=29},
  },
  corefus = {
    {color=blueGlow, pos={0,120,0}, size=44},
  },
  cfusionplant = {
    {color=blueGlow, pos={0,60,0}, size=28},
  },
  corufus = {
    {color={0.31773, 0.364366, 1.7444}, pos={0,340,-29}, size=135},
  },
  tllmedfusion = {
    {color=amberGlow, pos={-20,40,24}, size=13.9},
  },
  tllcoldfus = {
    {color=amberGlow, pos={0,62,0}, size=20},
  },
  tllefus = {
    {color=amberGlow, piece="emit1", size=50},
    {color=amberGlow, piece="emit2", size=50},
  },
  tllmegacoldfus = {
    {color=amberGlow, pos={0,90,0}, size=30.9},
  },
  tllufus = {
    {color={2.444, 0.32448, 0.07462}, pos={0,180,0}, size=79.5},
  },
  aafus = {
    {color=aafusGlow, lightMult=0.5, pos={-31,65,-10}, size=15},
    {color=aafusGlow, lightMult=0.5, pos={31,65,-10}, size=15},
  },
  afusionplant = {
    {color=afusionplantGlow, lightMult=0.5, pos={0,77,36}, size=15},
    {color=afusionplantGlow, lightMult=0.5, pos={0,77,-35}, size=15},
    {color=afusionplantGlow, lightMult=0.5, pos={61,77,0}, size=15},
    {color=afusionplantGlow, lightMult=0.5, pos={-61,77,0}, size=15},
  },
  armefus = {
    {color=armefusGlow, lightMult=0.5, pos={-57,123,33}, size=31.9},
    {color=armefusGlow, lightMult=0.5, pos={57,123,33}, size=31.9},
    {color=armefusGlow, lightMult=0.5, pos={0,123,-65}, size=31.9},
  },
  armufus = {
    {color=armufusGlow, lightMult=0.5, pos={80,220,80}, size=63},
    {color=armufusGlow, lightMult=0.5, pos={80,220,-80}, size=63},
    {color=armufusGlow, lightMult=0.5, pos={-80,220,-80}, size=63},
    {color=armufusGlow, lightMult=0.5, pos={-80,220,80}, size=63},
  },
  corestor = {
    {color={0.651, 0.487971, 0.0465}, pos={0,32,0}, size=24.14},
  },
  armestor = {
    {color={0.77, 0.583, 0.055}, pos={0,28,0}, size=16.94},
  },
  corses = {
    {color={1.48302, 1.1342, 0.107}, pos={0,40,0}, size=34.06},
  },
  armses = {
    {color={1.127, 0.8533, 0.0805}, pos={0,48,0}, size=29.9},
  },
  cordust = {
    {color={1.4229, 0.309672, 0.05508}, pos={0,67,-148}, size=22.14},
  },
  cjuno = {
    {color=violetGlow, pos={0,76,0}, size=17.55},
  },
  ajuno = {
    {color=violetGlow, pos={0,76,0}, size=17.55},
  },
  tlljuno = {
    {color=violetGlow, pos={0,60,0}, size=13.5},
  },
  talon_juno = {
    {color=violetGlow, pos={0,60,0}, size=13.5},
  },
}
