-- nightvision: Effet de vision de nuit par joueur + overlay HUD vert
-- Auteur: Vous + ChatGPT ; Licence: MIT

local storage = minetest.get_mod_storage()
local states = {} -- [pname] = { expiry = <unix time> or nil }
local hud_ids = {} -- [pname] = hud id

-- Texture de l'overlay. À placer dans nightvision/textures/
local HUD_TEX = "nightvision_overlay.png"

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function get_player(name_or_player)
  if type(name_or_player) == "string" then
    return minetest.get_player_by_name(name_or_player)
  end
  return name_or_player
end

local function add_overlay(player)
  if not player then return end
  local name = player:get_player_name()
  if hud_ids[name] then return end -- déjà présent
  -- Image plein écran semi-transparente, sous le HUD par défaut
  hud_ids[name] = player:hud_add({
    hud_elem_type = "image",
    position = {x = 0.5, y = 0.5},
    alignment = {x = 0, y = 0},
    scale = {x = -100, y = -100}, -- % de l'écran (x=-100 => 100% largeur)
    text = HUD_TEX,
    z_index = -400, -- catégorie "effets graphiques" (vignette, filtres)
  })
end

local function remove_overlay(player)
  if not player then return end
  local name = player:get_player_name()
  local id = hud_ids[name]
  if id then
    player:hud_remove(id)
    hud_ids[name] = nil
  end
end

local function enable(player, seconds)
  if not player then return false end
  local name = player:get_player_name()
  -- Forcer l’éclairage comme en plein jour
  player:override_day_night_ratio(1.0)
  add_overlay(player)
  states[name] = { expiry = seconds and (os.time() + math.floor(seconds)) or nil }
  if states[name].expiry then
    storage:set_string(name, tostring(states[name].expiry))
  else
    storage:set_string(name, "inf")
  end
  return true
end

local function disable(player)
  if not player then return false end
  local name = player:get_player_name()
  -- Retirer l’override (retour au comportement normal)
  player:override_day_night_ratio(nil)
  remove_overlay(player)
  states[name] = nil
  storage:set_string(name, "")
  return true
end

local function has(player)
  local name = type(player) == "string" and player or player:get_player_name()
  return states[name] ~= nil
end

nightvision = {
  enable = function(p, seconds) return enable(get_player(p), seconds) end,
  disable = function(p) return disable(get_player(p)) end,
  has = has,
}

-- Restauration à la connexion
minetest.register_on_joinplayer(function(player)
  local name = player:get_player_name()
  local s = storage:get_string(name)
  if s == "" then return end
  local function restore_leftover(expiry)
    if expiry and expiry > os.time() then
      enable(player, expiry - os.time())
    else
      storage:set_string(name, "")
    end
  end
  if s == "inf" then
    enable(player, nil)
  else
    restore_leftover(tonumber(s))
  end
end)

-- Nettoyage à la déconnexion (prudent)
minetest.register_on_leaveplayer(function(player)
  remove_overlay(player)
end)

-- Expiration automatique (si durée)
local acc = 0
minetest.register_globalstep(function(dtime)
  acc = acc + dtime
  if acc < 1 then return end
  acc = 0
  local now = os.time()
  for name, st in pairs(states) do
    if st.expiry and st.expiry <= now then
      local pl = minetest.get_player_by_name(name)
      if pl then
        disable(pl)
      else
        states[name] = nil
        storage:set_string(name, "")
      end
    end
  end
end)

-- (Optionnel) Privilège pour contrôler la commande /nv
minetest.register_privilege("nightvision", {
  description = "Activer la vision de nuit (/nv)",
  give_to_singleplayer = true,
})

-- Commande /nv
minetest.register_chatcommand("nv", {
  params = "[on|off|toggle|status|<secondes>]",
  description = "Active/désactive la vision de nuit pour vous-même. Ex: /nv 60",
  -- Pour exiger le privilège, décommentez la ligne suivante et commentez privs = {}
  -- privs = { nightvision = true },
  privs = {},
  func = function(name, param)
    local player = minetest.get_player_by_name(name)
    if not player then return false, "Joueur introuvable." end

    param = trim(param or "")
    if param == "" or param == "toggle" then
      if has(name) then
        disable(player)
        return true, "Vision de nuit: désactivée."
      else
        enable(player)
        return true, "Vision de nuit: activée (illimitée)."
      end
    elseif param == "on" then
      enable(player)
      return true, "Vision de nuit: activée (illimitée)."
    elseif param == "off" then
      disable(player)
      return true, "Vision de nuit: désactivée."
    elseif param == "status" then
      local st = states[name]
      if not st then
        return true, "Vision de nuit: désactivée."
      elseif st.expiry then
        local remain = math.max(0, st.expiry - os.time())
        return true, ("Vision de nuit: activée (%d s restantes)."):format(remain)
      else
        return true, "Vision de nuit: activée (illimitée)."
      end
    else
      local secs = tonumber(param)
      if not secs or secs <= 0 then
        return false, "Paramètre invalide. Utilisez on/off/toggle/status/<secondes>."
      end
      enable(player, secs)
      return true, ("Vision de nuit: activée pendant %d s."):format(secs)
    end
  end
})

-- (Optionnel) Désactiver à la mort (commentez pour conserver l’effet après mort)
minetest.register_on_dieplayer(function(player)
  disable(player)
end)
