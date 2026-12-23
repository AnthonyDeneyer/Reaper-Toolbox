-- @description DM MIDI Performance Editor
-- @author DM
-- @version 3.8
-- @changelog
--   + Envelopes : module Pattern -- un pattern rythmique sur les points de
--     la lane, édité dans la même fenêtre que le pattern de vélocité
--     (jusqu'à 4 cercles euclidiens avec leur poids, cycle, accents par
--     signature, rangée de pas à dessiner). Scale (un gate qui garde le
--     jeu) ou Replace ; Low / High ; Glide (marches franches -> onde
--     douce) ; Amount par lane. Chaque point prend le niveau du pas où il
--     tombe. Avant les Limits. Edges : des points ajoutés aux bords des
--     pas où le niveau change (une marche franche, ou le glissé avec
--     Glide), pour que même une courbe clairsemée fasse des marches.
--   + Envelopes, Pattern : du hasard -- Vary (chaque retour d'un pas a son
--     niveau, tout le pas bouge ensemble), Jitter (chaque point autour du
--     niveau de son pas), Reroll.
--   + Envelopes : résolution -- un point à chaque pas d'une grille (1/4 à
--     1/128, triolets) là où la courbe n'en a pas, lu sur la courbe ; Shape,
--     Pattern, Limits s'y appliquent. Option Only the grid : la courbe
--     rééchantillonnée (les points d'origine retirés, sauf les bouts).
--     Across gaps : comble aussi les trous de plus de 250 ms (une courbe
--     clairsemée, dessinée à la main).
--   + Envelopes : grille des mesures (groupes, temps) sur le graphe ; les
--     pas du pattern et leur niveau en bande quand il joue sur la lane.
--   + Pattern : Alt = des points, comme une enveloppe -- Alt + clic pose
--     un point (ou attrape celui sous la souris), glisser ne déplace que
--     lui (des droites vers ses voisins), Alt + clic droit le retire ; les
--     points s'affichent tant qu'Alt est tenu. Shift + Alt déplace toute la
--     courbe. Bouton Snap : le point (et le dessin, les limites) s'aimante
--     au grid -- pas du rythme en temps, notes du pool en hauteur --
--     seulement pendant l'édition : au repos la souris reste libre pour
--     attraper les points ; pendant un tracé, une croix montre où il tombe.
--   + Pattern : Fill octaves -- les trous du pool comblés par ses propres
--     notes à d'autres octaves (entre sa note la plus grave et la plus
--     aiguë) : un voicing écarté donne des arpèges liés, sans changer
--     l'harmonie.
--   + Pattern : ×N répète aussi la courbe dessinée à la main -- la courbe
--     est un cycle, répété N fois sur le pattern (gardé dans le pattern) ;
--     éditer une répétition les édite toutes. Les formes géométriques ne
--     génèrent plus qu'un cycle ; les figures remettent ×1.
--   + Pattern : le grid de la courbe et du rythme montre la métrique de la
--     sélection -- mesure, groupes (6/8 : 3+3, 7/8 : 2+2+3...), temps,
--     subdivisions.
--   + Pattern : clic droit + glisser sélectionne les points de la courbe
--     dans un rectangle (Shift : en plus) ; glisser l'un d'eux les déplace
--     ensemble (aimanté avec Snap), Delete les retire.
--   # Boutons et segments engagés : plus clairs que leur état de repos
--     (ils étaient plus sombres).
--   + Pattern : générateur de rythme, Quantize length -- chaque note dure
--     un pas du cercle qui la joue (1/16 pour un cercle de 16, 1/32 pour
--     32...) ; le Legato allonge de là. Avant le Polish : Hold tient
--     toujours au-delà.
--   # Pattern : une sélection dont la première note tombe un rien avant la
--     barre ne montrait plus qu'une note dans le graphe (et le pattern
--     partait une mesure trop tôt) ; les bouts de notes à cheval sur une
--     barre n'entrent plus dans le pool de la mesure voisine.
--   # Pattern : le graphe montre la première fenêtre qui a un vrai pool
--     (deux notes ou plus) -- une levée seule ne le réduit plus à une ligne.
--   # Pattern : en mode Curve, la courbe dessinée (sous la souris) reste le
--     trait vif ; celle qui joue, passée par les limites, en discret.
--   + Velocity : style Custom -- son propre pattern d'accents, dans une
--     fenêtre volante comme le générateur de rythme du Pattern : jusqu'à 4
--     cercles euclidiens (Pulse, Step, Rotation, Weight) sur un cycle
--     (temps, mesure, 2 / 4 mesures), et une rangée de pas à dessiner à la
--     main. Les cercles votent : là où ils tombent ensemble, l'accent ; là
--     où aucun, Low. Gardé d'une session à l'autre. Accents habituels par
--     signature (valse, mazurka, jig, tarentelle, aksak, shuffle 12/8...),
--     ceux de la sélection en tête. Les notes sont marquées sur la rangée ;
--     Fit to meter quand elles tombent entre les pas.
--   + Velocity : les tiges s'éditent à la main -- glisser une tête, ou
--     balayer pour dessiner ; clic droit retire la retouche.
--   + Pattern : générateur de rythme à la Tessera -- jusqu'à 4 cercles
--     euclidiens concentriques (Pulse, Step, Rotation) fusionnés sur un
--     cycle (temps, mesure, 2 / 4 mesures, pattern) ; polyrythmes ;
--     classiques euclidiens (Toussaint) ; Legato. Gardé dans le pattern.
--     Dans une fenêtre volante (Generate rhythm l'ouvre / la ferme).
--     La grille du pattern suit les cercles (un pas de grille = un pas de
--     cercle ; plusieurs cercles : cycle / PPCM des steps) ; grilles créées
--     au besoin (1/5, 1/7...).
--   + Pattern : Ctrl+Z / Ctrl+Y défont les éditions du pattern (courbe,
--     rythme, limites, réglages), Apply et Reset ; historique vide :
--     l'undo de REAPER.
--   # Pattern : Delete du dernier pattern sauf un -- "EndDisabled() too
--     many times".
--   + Pattern : module Polish -- pas plus de N attaques de la même note de
--     suite ; au-delà : la note voisine du pool (dans le sens de la courbe,
--     ou au-dessus / en dessous en alternance), ou la note tenue.
--   + Pattern : formes toutes faites (rampes, triangle, vague, carré...
--     ×N) et figures connues (arpèges, basse d'Alberti, pédales, Travis
--     picking...), toujours relatives au pool.
--   + Pattern : Limits comme l'onglet Envelopes -- plancher / plafond
--     dessinés sur la courbe, Rescale ou Clip ; gardés avec le pattern.
--   + Velocity / Envelopes (Shape) : la ligne s'attrape -- glisser le
--     segment sous la souris monte / descend ses deux nœuds ensemble.
--   + Pattern : Restack chords -- une note qui faisait partie d'un accord
--     de la sélection ramène ses voisines ; option : seulement dans la
--     même mesure / le même temps / la même croche que l'accord d'origine.
--   + Pattern : bibliothèque de patterns nommés (tous projets), Copy /
--     Paste en texte via le presse-papier.
--   + Pattern : grilles 1/1 à 1/64, triolets 1/4 T à 1/32 T, pointées. En
--     changeant de grille, une note d'un pas reste d'un pas (subdivisée ou
--     fusionnée) ; une note longue garde sa durée.
--   + Pattern : la courbe répartit le POOL des notes sélectionnées sur le
--     rythme, mise à l'échelle de ce pool (bas = sa note la plus grave, haut
--     = la plus aiguë), sans aucune hauteur ajoutée. Pool local par mesure
--     (réglage Pool), Length "Whole selection". Range retiré.
--   + Pattern : on écrit un mouvement (une courbe) et un rythme ; la courbe
--     se joue sur l'échelle des notes de chaque fenêtre. Learn lit le
--     rythme et le mouvement existants.
--   + Pattern : degrés chromatiques (12 par octave) au-dessus de la
--     fondamentale de chaque fenêtre ; seules les notes de l'harmonie sont
--     jouées. Learn (lire le pattern existant), Leftovers (en place /
--     intercalées / retirées). Longueur de mesure corrigée.
--   + Onglet Pattern : des patterns rythmiques (A, B...), une séquence
--     ("A B", "A A B A"), appliqués aux notes sélectionnées fenêtre par fenêtre.
--   + Commit (Envelopes et Velocity) : le résultat devient le nouvel état
--     de départ, pour enchaîner les éditions.
--   + Limits : entre les deux limites, curseur haut / bas et glisser les
--     déplace ensemble.
--   + Barre du graphe : contrôles segmentés titrés, Edit [Shape | Limits]
--     et Limits [Rescale | Clip]. Infobulles (après un temps de survol) sur
--     tous les contrôles.
--   + Alt + glisser : déplace toute la limite (Range) ou toute la forme
--     (nœuds, Envelopes et Velocity) d'un bloc.
--   + Range : Ctrl + glisser trace une ligne horizontale. Zoom vertical
--     commun aux deux onglets.
--   + Range : Scale | Clamp. Les limites s'appliquent à tous les points
--     (Keep edges ne les en protège plus).
--   + Zoom / scroll vertical des graphes avec les raccourcis du MIDI editor
--     de l'utilisateur, et "Fit to Display". Velocity : ligne du 0,
--     graduation qui suit le zoom.
--   + Envelopes : mode Range -- un plancher et un plafond dessinés à main
--     levée (Shift : droite) entre lesquels la courbe est squish / expand.
--   + Renommé (ex "Smooth Selected Envelope Points"), interface en onglets,
--     redimensionnable et dockable.
--   + Onglet Velocity : édition globale, forme, et patterns métriques selon
--     la signature rythmique, avec variation.
--   + Toggle Auto channel (ex script "MPE Envelope Auto Channel Switch").
-- @about
--   Les outils MIDI de performance (MPE) dans une seule fenêtre ReaImGui, au
--   thème du DM XYZ-Pad. Agit sur la take du MIDI editor actif.
--
--   ENVELOPES -- les points CC sélectionnés (pressure, pitch bend, CC74...).
--   Chaque channel / lane est traité à part, et une courbe est coupée en
--   segments aux trous (notes successives sur le même channel).
--     Smooth  : rayon du lissage gaussien (ms).
--     Amount  : mélange original / lissé.
--     Thin    : réduit le nombre de points (Ramer-Douglas-Peucker).
--     Keep edges : premier et dernier point de chaque segment fixes.
--     Graphe  : la forme globale (tendance, réglée par Trend) de la lane
--       choisie. Les nœuds tirés y ajoutent une correction douce à chaque
--       point : le détail (vibrato...) est gardé, seule la forme bouge.
--     Range   : un plancher et un plafond, dessinés à main levée (Shift +
--       glisser : une droite). La plage d'origine de la lane est remappée
--       entre les deux à chaque instant (Scale : plus serré = squish, plus
--       large = expand), ou seuls les points qui dépassent sont ramenés
--       (Clamp). S'applique à tous les points, Keep edges ou non.
--       Double-clic : remet la limite la plus proche.
--
--   VELOCITY -- les notes sélectionnées.
--     Offset  : ajoute / retire à toutes les vélocités.
--     Spread  : resserre (< 100 %) ou étale (> 100 %) autour de la moyenne.
--     Module PATTERN : Amount (mélange vers le pattern choisi), Low / High,
--       Vary (variation aléatoire) et Reroll (un autre tirage).
--     Le pattern lit la signature rythmique sous chaque note : temps fort de
--     la mesure, temps forts des groupes (4/4 = 2+2, 6/8 = 3+3, 5/4 = 3+2,
--     7/8 = 2+2+3...), temps, contretemps, doubles. Downbeat marque les temps
--     forts, Backbeat les 2 et 4, Offbeat les contretemps, Flat rien (seule
--     la variation reste : humanize). Low / High : la plage de vélocité.
--     Custom : son propre pattern (fenêtre volante) -- des cercles
--     euclidiens qui votent (là où ils tombent ensemble : l'accent), et une
--     rangée de pas dessinable ; chaque note prend le niveau du pas le plus
--     proche dans le cycle.
--     Tiges : glisser une tête règle sa vélocité, balayer dessine ; clic
--     droit retire la retouche (gardée par-dessus les autres réglages).
--     Graphe  : les vélocités sur la grille des mesures ; les nœuds dessinent
--       une forme globale (crescendo...) ajoutée à chaque note.
--
--   PATTERN -- changer la forme d'accords ou de mélodies déjà écrits, sans
--   les rejouer : on écrit un MOUVEMENT, pas des notes. Un pattern, c'est un
--   RYTHME (une piste de pas) et une COURBE (dessinée comme les limites :
--   Shift droite, Ctrl à plat, Alt tout déplacer). La sélection est découpée
--   en fenêtres de la longueur du pattern (ou toute la sélection), dans
--   l'ordre de la Sequence. À chaque pas du rythme, le POOL -- les notes
--   sélectionnées qui sonnent dans sa mesure -- est rangé de la plus grave
--   à la plus aiguë, et la hauteur de la courbe y choisit une note (une
--   même note peut revenir, aucune hauteur n'est ajoutée). Le même geste se
--   joue donc avec les notes de chaque accord. Learn lit le rythme et le
--   mouvement déjà écrits dans la première fenêtre. Leftovers : les notes
--   que le pattern ne joue pas restent en place, sont intercalées dans les
--   pas libres, ou retirées. Apply remplace les notes ; ensuite les
--   éditions sont en direct.
--
--   AUTO CHANNEL -- quand la souris survole une CC lane, le filtre de channel
--   du MIDI editor suit la note MPE la plus proche (requiert SWS).
--
--   ZOOM -- les graphes zooment et scrollent verticalement avec les gestes
--   assignés dans la section MIDI Editor de REAPER (View: Zoom in / out
--   vertically, Zoom / Scroll vertically mousewheel) ; Fit to Display cadre
--   la vue sur les données.
--
--   Double-clic sur un fader : valeur par défaut. Nœuds : glisser ;
--   double-clic ajoute (ou remet à zéro) ; clic droit supprime.
--   Tout est recalculé depuis l'état capturé : faders et nœuds peuvent aller
--   et venir sans dégrader les données. Une modification faite ailleurs
--   (sélection, undo...) recapture et remet les faders à zéro. Un point
--   d'undo est créé au relâchement.
--   Requiert ReaImGui 0.10+, SWS pour Auto channel.

----------------------------------------------------------------------------
-- Réglages
----------------------------------------------------------------------------

local SCRIPT_NAME   = 'MIDI Performance Editor'
local EXT_SECTION   = 'DM_MIDI_PerformanceEditor'
local MAX_SMOOTH_MS = 500    -- Smooth à fond (le fader est quadratique)
local MAX_THIN_TOL  = 0.08   -- Thin à fond : 8 % de la plage de valeur
local GAP_SPLIT     = 0.25   -- s : un trou plus long coupe la courbe en deux
local EDGE_FADE     = 0.05   -- s : la correction s'éteint vers les bords (Keep edges)
local MAX_OFFSET    = 64     -- Offset de vélocité à fond
local MAX_VARY      = 32     -- Vary à fond (± vélocité)

-- Auto channel (repris de DM_MIDI_MPE_EnvelopeAutoChannelSwitch)
local CHAN_ACTION_BASE = 40482  -- "Channel 1" du filtre ; + chan (0-15)
local SEARCH_RADIUS    = 0.15   -- s autour du curseur
local HYSTERESIS       = 0.04   -- s : marge avant de quitter le channel courant

----------------------------------------------------------------------------
-- ReaImGui
----------------------------------------------------------------------------

if not reaper.ImGui_GetBuiltinPath then
  reaper.ShowMessageBox('Ce script requiert ReaImGui 0.10+ (via ReaPack).', SCRIPT_NAME, 0)
  return
end
package.path = reaper.ImGui_GetBuiltinPath() .. '/?.lua;' .. package.path
local ImGui = require 'imgui' '0.10'

-- Le shim lève une erreur sur un nom absent : on demande poliment.
local function sym(name)
  local ok, v = pcall(function() return ImGui[name] end)
  if ok then return v end
  return nil
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

----------------------------------------------------------------------------
-- Thème (repris de DM-XYZ-Pad : lib/core/palette.lua + lib/ui/theme.lua)
----------------------------------------------------------------------------

local ROLES = {
  hue = 0,
  bg = 0x121317FF, surface = 0x191B20FF, raised = 0x20232AFF,
  button = 0x282C34FF, field = 0x2E313EFF, stroke = 0x2B2F37FF,
  stroke_strong = 0x3A3F49FF, selected_row = 0x282C34FF,
  text = 0xE7E9EEFF, muted = 0x8B919CFF, faint = 0x5D636EFF,
  accent = 0x5B8CFFFF, accent_soft = 0x5B8CFF29,
  hover = 0.05, press = -0.05,
}

-- Le thème que l'utilisateur a réglé dans le XYZ-Pad, s'il existe.
do
  local f = io.open(reaper.GetResourcePath() .. '/DM-XYZ-Pad/theme.txt', 'r')
  if f then
    for line in f:lines() do
      local k, v = line:match('^%s*([%w_]+)%s*=%s*(%S+)')
      if k and ROLES[k] ~= nil then
        if k == 'hue' or k == 'hover' or k == 'press' then
          ROLES[k] = tonumber(v) or ROLES[k]
        elseif v:match('^%x%x%x%x%x%x%x%x$') then
          ROLES[k] = tonumber(v, 16)
        end
      end
    end
    f:close()
  end
end

local function with_alpha(c, a) return (c & 0xFFFFFF00) | (a & 0xFF) end

local function shade(c, k)
  local out = c & 0xFF
  if k > 0 then out = math.floor(out + (255 - out) * k + 0.5) end
  for shift = 8, 24, 8 do
    local v = (c >> shift) & 0xFF
    v = k >= 0 and v + (255 - v) * k or v * (1 + k)
    out = out | (math.floor(v + 0.5) << shift)
  end
  return out
end

-- Une couleur translucide posée sur une autre, rendue opaque.
local function over(c, under)
  local a = (c & 0xFF) / 255
  local out = 0xFF
  for shift = 8, 24, 8 do
    local f, u = (c >> shift) & 0xFF, (under >> shift) & 0xFF
    out = out | (math.floor(u + (f - u) * a + 0.5) << shift)
  end
  return out
end

-- Rotation de teinte (saturation, valeur, alpha gardés), comme le XYZ-Pad.
local function rotate(c, deg)
  local r, g, b = (c >> 24) & 0xFF, (c >> 16) & 0xFF, (c >> 8) & 0xFF
  local max, min = math.max(r, g, b), math.min(r, g, b)
  if (deg or 0) % 360 == 0 or max == min then return c end
  local d = max - min
  local h
  if max == r then h = 60 * (((g - b) / d) % 6)
  elseif max == g then h = 60 * ((b - r) / d + 2)
  else h = 60 * ((r - g) / d + 4) end
  h = (h + deg) % 360
  local x = min + d * (1 - math.abs((h / 60) % 2 - 1))
  if h < 60 then r, g, b = max, x, min
  elseif h < 120 then r, g, b = x, max, min
  elseif h < 180 then r, g, b = min, max, x
  elseif h < 240 then r, g, b = min, x, max
  elseif h < 300 then r, g, b = x, min, max
  else r, g, b = max, min, x end
  local function byte(v) return clamp(math.floor(v + 0.5), 0, 255) end
  return (byte(r) << 24) | (byte(g) << 16) | (byte(b) << 8) | (c & 0xFF)
end

local P = {}
for k, v in pairs(ROLES) do
  if k ~= 'hue' and k ~= 'hover' and k ~= 'press' then P[k] = rotate(v, ROLES.hue) end
end
local function hover_of(c) return shade(c, ROLES.hover) end
local function active_of(c) return shade(c, ROLES.press) end

local COLOURS = {
  { 'Col_WindowBg',          P.bg },
  { 'Col_ChildBg',           P.surface },
  { 'Col_PopupBg',           P.raised },
  { 'Col_Border',            P.stroke },
  { 'Col_Separator',         P.stroke },
  { 'Col_Text',              P.text },
  { 'Col_TextDisabled',      P.muted },
  { 'Col_FrameBg',           P.field },
  { 'Col_FrameBgHovered',    hover_of(P.field) },
  { 'Col_FrameBgActive',     active_of(P.field) },
  { 'Col_TitleBg',           P.bg },
  { 'Col_TitleBgActive',     P.surface },
  { 'Col_TitleBgCollapsed',  P.bg },
  { 'Col_Button',            P.button },
  { 'Col_ButtonHovered',     hover_of(P.button) },
  { 'Col_ButtonActive',      active_of(P.button) },
  { 'Col_Header',            P.raised },
  { 'Col_HeaderHovered',     hover_of(P.raised) },
  { 'Col_HeaderActive',      active_of(P.raised) },
  { 'Col_CheckMark',         P.accent },
  { 'Col_SliderGrab',        P.accent },
  { 'Col_SliderGrabActive',  active_of(P.accent) },
  { 'Col_ScrollbarBg',       0x00000000 },
  { 'Col_ScrollbarGrab',     P.stroke_strong },
  { 'Col_ResizeGrip',        with_alpha(P.stroke, 0x40) },
  { 'Col_ResizeGripHovered', hover_of(with_alpha(P.stroke, 0x40)) },
  { 'Col_ResizeGripActive',  active_of(with_alpha(P.stroke, 0x40)) },
}

local STYLE_VARS = {
  { 'StyleVar_WindowRounding',    { 10.0 } },
  { 'StyleVar_ChildRounding',     { 10.0 } },
  { 'StyleVar_PopupRounding',     { 10.0 } },
  { 'StyleVar_FrameRounding',     { 7.0 } },
  { 'StyleVar_GrabRounding',      { 5.0 } },
  { 'StyleVar_ScrollbarRounding', { 5.0 } },
  { 'StyleVar_WindowPadding',     { 14.0, 12.0 } },
  { 'StyleVar_ItemSpacing',       { 8.0, 8.0 } },
  { 'StyleVar_FrameBorderSize',   { 0.0 } },
  { 'StyleVar_GrabMinSize',       { 14.0 } },
}
local SPACING = 8

-- Le segment engagé du XYZ-Pad : la teinte de l'accent posée sur le fond.
-- (designer, 2026-11-21) : engagé = PLUS CLAIR que le bouton au repos,
-- l'accent posé à ~45 % sur le bouton -- pas plus sombre que lui.
local ENGAGED = over(with_alpha(P.accent, 0x73), P.button)
local KNOB = 0xC9CED8FF

-- Les couleurs des courbes du XYZ-Pad, une par channel.
local CHANNEL_COLOURS = {
  0xDD5F5FFF, 0x5FDDDDFF, 0xDDDD5FFF, 0x5F5FDDFF, 0x5FDD5FFF, 0xDD5FDDFF,
  0xDD9E5FFF, 0x5F9EDDFF, 0x9EDD5FFF, 0x9E5FDDFF, 0x5FDD9EFF, 0xDD5F9EFF,
}
local function channel_colour(chan) return CHANNEL_COLOURS[(chan % #CHANNEL_COLOURS) + 1] end

local function push_lists(ctx, colours, vars)
  local nc, nv = 0, 0
  for _, one in ipairs(colours) do
    local id = sym(one[1])
    if id then ImGui.PushStyleColor(ctx, id, one[2]); nc = nc + 1 end
  end
  for _, one in ipairs(vars or {}) do
    local id, v = sym(one[1]), one[2]
    if id then
      if #v == 2 then ImGui.PushStyleVar(ctx, id, v[1], v[2]) else ImGui.PushStyleVar(ctx, id, v[1]) end
      nv = nv + 1
    end
  end
  return nc, nv
end

local function pop_lists(ctx, nc, nv)
  if nv > 0 then ImGui.PopStyleVar(ctx, nv) end
  if nc > 0 then ImGui.PopStyleColor(ctx, nc) end
end

-- Le bouton "SolidButton" du XYZ-Pad : fill Button + liseré 1 px en stroke.
-- Engagé : la teinte de l'accent, liseré gardé.
local function solid_button(ctx, label, w, h, engaged)
  local colours = { { 'Col_Border', P.stroke } }
  if engaged then
    colours[#colours + 1] = { 'Col_Button', ENGAGED }
    colours[#colours + 1] = { 'Col_ButtonHovered', hover_of(ENGAGED) }
    colours[#colours + 1] = { 'Col_ButtonActive', active_of(ENGAGED) }
  end
  local nc, nv = push_lists(ctx, colours, { { 'StyleVar_FrameBorderSize', { 1.0 } } })
  local pressed = ImGui.Button(ctx, label, w or 0, h or 0)
  pop_lists(ctx, nc, nv)
  return pressed
end

local function text_coloured(ctx, colour, s)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, colour)
  ImGui.Text(ctx, s)
  ImGui.PopStyleColor(ctx)
end

-- L'infobulle du dernier item, seulement après un temps de survol (le
-- "delay normal" d'ImGui), même s'il est désactivé ; le texte revient à la
-- ligne au-delà de 320 px.
local TIP_FLAGS = (sym('HoveredFlags_DelayNormal') or 0) | (sym('HoveredFlags_NoSharedDelay') or 0)
                | (sym('HoveredFlags_AllowWhenDisabled') or 0)
local function tip(ctx, text)
  if not text or not ImGui.IsItemHovered(ctx, TIP_FLAGS) then return end
  if ImGui.BeginTooltip(ctx) then
    ImGui.PushTextWrapPos(ctx, 320)
    ImGui.Text(ctx, text)
    ImGui.PopTextWrapPos(ctx)
    ImGui.EndTooltip(ctx)
  end
end

-- UN CONTRÔLE SEGMENTÉ, comme ceux du XYZ-Pad : des cases accolées dans un
-- puits, celle choisie dans la teinte de l'accent. `options` : { key,
-- label, tip }. Retourne la clé cliquée (si elle change), et la largeur.
local function segmented_width(ctx, options)
  local cell = 0
  for _, o in ipairs(options) do cell = math.max(cell, ImGui.CalcTextSize(ctx, o.label) + 22) end
  return cell * #options + 4, cell
end

local function segmented(ctx, id, options, current, enabled)
  local total, cell = segmented_width(ctx, options)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local h = ImGui.GetFrameHeight(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + total, y + h, P.bg, 7.0)
  ImGui.DrawList_AddRect(dl, x, y, x + total, y + h, P.stroke, 7.0)
  if not enabled then ImGui.BeginDisabled(ctx) end
  local picked = nil
  local overlay_hover = 0xFFFFFF00 | math.floor(ROLES.hover * 255 + 0.5)
  local overlay_press = 0x00000000 | math.floor(-ROLES.press * 255 + 0.5)
  for i, o in ipairs(options) do
    ImGui.SetCursorScreenPos(ctx, x + 2 + (i - 1) * cell, y + 2)
    local on = o.key == current
    local colours = on and {
      { 'Col_Button', ENGAGED }, { 'Col_ButtonHovered', hover_of(ENGAGED) },
      { 'Col_ButtonActive', active_of(ENGAGED) }, { 'Col_Text', P.text },
    } or {
      { 'Col_Button', 0x00000000 }, { 'Col_ButtonHovered', overlay_hover },
      { 'Col_ButtonActive', overlay_press }, { 'Col_Text', P.muted },
    }
    local nc, nv = push_lists(ctx, colours, { { 'StyleVar_FrameRounding', { 5.0 } }, { 'StyleVar_FrameBorderSize', { 0.0 } } })
    if ImGui.Button(ctx, o.label .. '##' .. id .. i, cell, h - 4) and not on then picked = o.key end
    pop_lists(ctx, nc, nv)
    tip(ctx, o.tip)
  end
  if not enabled then ImGui.EndDisabled(ctx) end
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.Dummy(ctx, total, h)
  return picked
end

-- L'interrupteur du XYZ-Pad (switch-on / switch-off / knob), et son label.
local function switch(ctx, id, on, label, enabled)
  local w, h = 30, 16
  local clicked = ImGui.InvisibleButton(ctx, id, w, h) and enabled
  local hovered = ImGui.IsItemHovered(ctx) and enabled
  local x, y = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  local track = not enabled and P.stroke or (on and P.accent or P.stroke_strong)
  if hovered then track = hover_of(track) end
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, track, h * 0.5)
  local kx = on and (x + w - h * 0.5) or (x + h * 0.5)
  ImGui.DrawList_AddCircleFilled(dl, kx, y + h * 0.5, h * 0.5 - 2.5, enabled and KNOB or P.faint)
  ImGui.SameLine(ctx, 0, 6)
  text_coloured(ctx, enabled and P.text or P.muted, label)
  return clicked
end

local function switch_width(ctx, label) return 30 + 6 + ImGui.CalcTextSize(ctx, label) end

----------------------------------------------------------------------------
-- Données MIDI communes
----------------------------------------------------------------------------

local function parse_events(buf)
  local events, pos, ppq, len = {}, 1, 0, #buf
  while pos < len do
    local offset, flags, msg
    offset, flags, msg, pos = string.unpack('i4Bs4', buf, pos)
    ppq = ppq + offset
    events[#events + 1] = { ppq = ppq, flags = flags, msg = msg }
  end
  return events
end

-- Reconstruit un buffer : `msg_of(i, e)` donne le message (nil = retiré),
-- `flags_of(i, e)` les flags.
local function build_buffer(events, msg_of, flags_of)
  local parts, last = {}, 0
  for i, e in ipairs(events) do
    local msg = msg_of(i, e)
    if msg then
      parts[#parts + 1] = string.pack('i4Bs4', e.ppq - last, flags_of(i, e), msg)
      last = e.ppq
    end
  end
  return table.concat(parts)
end

-- Pseudo-aléatoire stable : la même note garde le même tirage pour un seed.
local function rnd(seed, i)
  local x = math.sin(seed * 12.9898 + i * 78.233) * 43758.5453
  return (x - math.floor(x)) * 2 - 1
end

----------------------------------------------------------------------------
-- Envelopes : capture et traitement
----------------------------------------------------------------------------

-- Types d'événements lissables : poly AT, CC, channel pressure, pitch bend.
local SMOOTHABLE = { [0xA0] = true, [0xB0] = true, [0xD0] = true, [0xE0] = true }

-- La clé d'une courbe (lane + channel), sa lane seule, son channel.
local function cc_key(msg)
  local status = msg:byte(1) or 0
  local kind = status & 0xF0
  if not SMOOTHABLE[kind] then return nil end
  if (kind == 0xD0 and #msg < 2) or (kind ~= 0xD0 and #msg < 3) then return nil end
  local chan = status & 0x0F
  local lane = kind * 128
  if kind == 0xB0 then lane = lane + msg:byte(2) end
  local key = lane * 16 + chan
  if kind == 0xA0 then key = key * 128 + msg:byte(2) end   -- poly AT : une courbe par note
  return key, kind, lane, chan
end

local function lane_name(lane)
  local kind, cc = lane // 128, lane % 128
  if kind == 0xE0 then return 'Pitch bend' end
  if kind == 0xD0 then return 'Pressure' end
  if kind == 0xA0 then return 'Poly AT' end
  return 'CC ' .. cc
end

local function read_value(kind, msg)
  if kind == 0xE0 then return (msg:byte(3) * 128 + msg:byte(2)) / 16383 end
  if kind == 0xD0 then return msg:byte(2) / 127 end
  return msg:byte(3) / 127
end

local function write_value(kind, msg, v)
  v = clamp(v, 0, 1)
  local status = msg:byte(1)
  if kind == 0xE0 then
    local n = math.floor(v * 16383 + 0.5)
    return string.char(status, n & 0x7F, n >> 7)
  end
  local n = math.floor(v * 127 + 0.5)
  if kind == 0xD0 then return string.char(status, n) end
  return string.char(status, msg:byte(2), n)
end

local function is_ccbz(msg)
  return msg:byte(1) == 0xFF and msg:find('CCBZ', 1, true) ~= nil
end

local function capture_env(take, buf)
  local events = parse_events(buf)
  local prev_target = nil
  for i, e in ipairs(events) do
    e.i = i   -- sa place, pour y glisser les points ajoutés (pattern)
    local key, kind, lane, chan = cc_key(e.msg)
    if key then
      e.key, e.kind, e.lane, e.chan = key, kind, lane, chan
      if e.flags & 1 == 1 then
        e.target = true
        e.value = read_value(kind, e.msg)
        e.time = reaper.MIDI_GetProjTimeFromPPQPos(take, e.ppq)
        -- u, bar, num : la place du point dans la mesure, pour le pattern
        -- rythmique (comme les notes du pattern de vélocité).
        local qn = reaper.MIDI_GetProjQNFromPPQPos(take, e.ppq)
        local num, denom = reaper.TimeMap_GetTimeSigAtTime(0, e.time)
        local bar, qs = reaper.TimeMap_QNToMeasures(0, qn)
        e.u, e.bar, e.num, e.denom, e.qs = (qn - qs) * denom / 4, bar, num, denom, qs
      end
    elseif prev_target and is_ccbz(e.msg) and e.ppq == events[prev_target].ppq then
      e.bz_of = prev_target   -- tension bézier du point précédent
    end
    prev_target = e.target and i or nil
  end

  local segments, open, curves, count = {}, {}, {}, 0
  local lanes, lane_by_key = {}, {}
  for i, e in ipairs(events) do
    if e.key then
      local seg = open[e.key]
      if e.target then
        count = count + 1
        curves[e.key] = true
        local after_gap = nil
        if seg and e.time - events[seg[#seg]].time > GAP_SPLIT then after_gap, seg = seg, nil end
        if not seg then
          -- after_gap : le segment de la même courbe avant un trou de temps
          -- (pas après un point non sélectionné) -- la résolution le comble.
          seg = { lane = e.lane, chan = e.chan, after_gap = after_gap }
          segments[#segments + 1] = seg
          open[e.key] = seg
          local L = lane_by_key[e.lane]
          if not L then
            L = { key = e.lane, name = lane_name(e.lane), segs = {}, t0 = e.time, t1 = e.time,
                  lo = e.value, hi = e.value }
            lane_by_key[e.lane] = L
            lanes[#lanes + 1] = L
          end
          L.segs[#L.segs + 1] = seg
        end
        seg[#seg + 1] = i
        local L = lane_by_key[e.lane]
        L.t0, L.t1 = math.min(L.t0, e.time), math.max(L.t1, e.time)
        L.lo, L.hi = math.min(L.lo, e.value), math.max(L.hi, e.value)
      elseif seg then
        open[e.key] = nil   -- un point non sélectionné ferme le segment
      end
    end
  end
  table.sort(lanes, function(a, b) return a.key < b.key end)

  local ncurves = 0
  for _ in pairs(curves) do ncurves = ncurves + 1 end

  -- Les mesures comptées depuis celle du premier point (les cycles de
  -- plusieurs mesures du pattern partent de là).
  local bar0, first = math.huge, nil
  for _, e in ipairs(events) do
    if e.target and e.bar < bar0 then bar0, first = e.bar, e end
  end
  local t_end = nil
  for _, e in ipairs(events) do
    if e.target then e.bar, t_end = e.bar - bar0, math.max(t_end or e.time, e.time) end
  end

  return {
    take = take, buf = buf, events = events, segments = segments,
    lanes = lanes, lane_by_key = lane_by_key,
    count = count, curves = ncurves, out_count = count,
    num = first and first.num, denom = first and first.denom,
    qs0 = first and first.qs, t_end = t_end,   -- d'où partent les cycles ; le dernier point
    t_start = first and first.time, bar0 = bar0,
  }
end

-- Gaussien sur le temps réel. Avec keep_edges, le rayon se resserre vers
-- les bords du segment : premier et dernier point fixes, sans cassure.
local function gaussian(t, v, radius, keep_edges)
  local n, out = #t, {}
  for i = 1, n do
    local r = radius
    if keep_edges then r = math.min(r, t[i] - t[1], t[n] - t[i]) end
    if r <= 1e-6 then
      out[i] = v[i]
    else
      local inv = 1 / (r * 0.5)
      local sw, s = 0, 0
      local j = i
      while j >= 1 and t[i] - t[j] <= r do
        local x = (t[i] - t[j]) * inv
        local w = math.exp(-0.5 * x * x)
        sw, s = sw + w, s + w * v[j]
        j = j - 1
      end
      j = i + 1
      while j <= n and t[j] - t[i] <= r do
        local x = (t[j] - t[i]) * inv
        local w = math.exp(-0.5 * x * x)
        sw, s = sw + w, s + w * v[j]
        j = j + 1
      end
      out[i] = s / sw
    end
  end
  return out
end

-- Ramer-Douglas-Peucker sur l'écart vertical : les points à garder.
local function thin(t, v, tol)
  local n = #t
  local keep = { [1] = true, [n] = true }
  local stack = { { 1, n } }
  while #stack > 0 do
    local a, b = table.unpack(table.remove(stack))
    if b > a + 1 then
      local dt = t[b] - t[a]
      local worst, at = -1, nil
      for k = a + 1, b - 1 do
        local lin = dt > 0 and v[a] + (v[b] - v[a]) * (t[k] - t[a]) / dt or v[a]
        local d = math.abs(v[k] - lin)
        if d > worst then worst, at = d, k end
      end
      if worst > tol then
        keep[at] = true
        stack[#stack + 1] = { a, at }
        stack[#stack + 1] = { at, b }
      end
    end
  end
  return keep
end

-- Nœuds { t, d } triés par temps, interpolés en cubique monotone
-- (Fritsch-Carlson) : doux, sans dépassement. Hors des nœuds, le bord.
local function make_interp(nodes)
  local n = #nodes
  local t, d, m = {}, {}, {}
  for i, node in ipairs(nodes) do t[i], d[i] = node.t, node.d end
  if n == 0 then return function() return 0 end end
  if n == 1 then return function() return d[1] end end
  local slope = {}
  for i = 1, n - 1 do
    local h = t[i + 1] - t[i]
    slope[i] = h > 0 and (d[i + 1] - d[i]) / h or 0
  end
  m[1], m[n] = slope[1], slope[n - 1]
  for i = 2, n - 1 do
    m[i] = (slope[i - 1] * slope[i] <= 0) and 0 or (slope[i - 1] + slope[i]) * 0.5
  end
  for i = 1, n - 1 do
    if slope[i] == 0 then
      m[i], m[i + 1] = 0, 0
    else
      local a, b = m[i] / slope[i], m[i + 1] / slope[i]
      local s = a * a + b * b
      if s > 9 then
        local tau = 3 / math.sqrt(s)
        m[i], m[i + 1] = tau * a * slope[i], tau * b * slope[i]
      end
    end
  end
  return function(x)
    if x <= t[1] then return d[1] end
    if x >= t[n] then return d[n] end
    local k = 1
    while x > t[k + 1] do k = k + 1 end
    local h = t[k + 1] - t[k]
    if h <= 0 then return d[k] end
    local s = (x - t[k]) / h
    local s2, s3 = s * s, s * s * s
    return (2 * s3 - 3 * s2 + 1) * d[k] + (s3 - 2 * s2 + s) * h * m[k]
         + (-2 * s3 + 3 * s2) * d[k + 1] + (s3 - s2) * h * m[k + 1]
  end
end

local function shape_is_flat(nodes)
  for _, node in ipairs(nodes or {}) do
    if math.abs(node.d) > 1e-9 then return false end
  end
  return true
end

-- LES LIMITES (Range) d'une lane : un plancher et un plafond dessinés,
-- chacun une polyligne { t, v } triée par temps, interpolée en linéaire --
-- d'où les droites. La plage d'origine de la lane [lo, hi] est remappée,
-- à chaque instant, entre le plancher et le plafond : squish en dedans,
-- expand au-delà. Par défaut, deux droites sur lo et hi : rien ne bouge.
local function default_limits(L)
  local hi = math.max(L.hi, L.lo + 1e-6)
  return {
    lo = L.lo, hi = hi,
    floor = { { t = L.t0, v = L.lo }, { t = L.t1, v = L.lo } },
    ceil  = { { t = L.t0, v = hi },   { t = L.t1, v = hi } },
  }
end

local function poly_at(pts, x)
  local n = #pts
  if x <= pts[1].t then return pts[1].v end
  if x >= pts[n].t then return pts[n].v end
  local k = 1
  while x > pts[k + 1].t do k = k + 1 end
  local a, b = pts[k], pts[k + 1]
  local h = b.t - a.t
  if h <= 0 then return b.v end
  return a.v + (b.v - a.v) * (x - a.t) / h
end

local function limits_are_flat(R)
  if not R then return true end
  for _, p in ipairs(R.floor) do if math.abs(p.v - R.lo) > 1e-9 then return false end end
  for _, p in ipairs(R.ceil) do if math.abs(p.v - R.hi) > 1e-9 then return false end end
  return true
end

-- Lissage, correction de forme, limites, réduction ; remplit la vue de
-- chaque segment et retourne le buffer complet. Les ppq ne changent jamais.
-- `ep` (optionnel) : le pattern rythmique -- { amount = [lane] = 0..1,
-- at = function(event) -> niveau 0..1, low, high, mode, edges =
-- function(ppq0, ppq1) -> { { ppq, t, w }... } les points à ajouter aux
-- bords des pas (option), res = function(ppq0, ppq1) -> { { ppq, t, u, bar,
-- num } } les points de la grille de résolution (option), res_only, gaps }.
local function render_env(snap, params, shapes, ranges, ep)
  local events = snap.events
  local values, drop, linear, added = {}, {}, {}, {}
  local radius = MAX_SMOOTH_MS * params.smooth * params.smooth / 1000
  local tol = MAX_THIN_TOL * params.thin * params.thin
  local out_count = 0
  local interps = {}

  for _, seg in ipairs(snap.segments) do
    local n = #seg
    local t, v = {}, {}
    for k, idx in ipairs(seg) do t[k], v[k] = events[idx].time, events[idx].value end

    local result = {}
    if n >= 3 and radius > 0 and params.amount > 0 then
      local sm = gaussian(t, v, radius, params.keep_edges)
      for k = 1, n do result[k] = v[k] + (sm[k] - v[k]) * params.amount end
    else
      for k = 1, n do result[k] = v[k] end
    end

    seg.trend = gaussian(t, result, params.trend, true)

    -- Keep edges : la forme s'éteint vers les bords du segment.
    local fade = {}
    local fade_len = math.min(EDGE_FADE, (t[n] - t[1]) / 4)
    for k = 1, n do
      fade[k] = 1
      if params.keep_edges then
        fade[k] = fade_len > 0 and clamp(math.min(t[k] - t[1], t[n] - t[k]) / fade_len, 0, 1) or 0
      end
    end

    local nodes = shapes[seg.lane]
    if not shape_is_flat(nodes) then
      local f = interps[seg.lane]
      if not f then f = make_interp(nodes); interps[seg.lane] = f end
      for k = 1, n do result[k] = clamp(result[k] + f(t[k]) * fade[k], 0, 1) end
    end

    -- LE PATTERN RYTHMIQUE puis LES LIMITES, valeur par valeur (les points
    -- ajoutés aux bords des pas passent par le même chemin).
    -- Pattern : le niveau du pas (0..1) où tombe le point. Scale : la
    -- courbe multipliée par un gain entre Low et High (un gate qui garde le
    -- jeu) ; Replace : la valeur entre Low et High. Avant les limites, qui
    -- restent le dernier mot.
    local amt = ep and ep.amount[seg.lane] or 0
    local R = ranges and ranges[seg.lane]
    local limited = not limits_are_flat(R)
    local function post(x, tt, w, jkey)
      if w then
        if ep.jitter then w = clamp(w + ep.jitter(jkey), 0, 1) end
        local g = ep.low + (ep.high - ep.low) * w
        local target = ep.mode == 'set' and g or x * g
        x = clamp(x + (target - x) * amt, 0, 1)
      end
      if limited then
        local fl, ce = poly_at(R.floor, tt), poly_at(R.ceil, tt)
        if ce < fl then fl, ce = ce, fl end
        if params.range_op == 'clamp' then
          x = clamp(x, fl, ce)                                    -- écrête ce qui dépasse
        else
          x = fl + (x - R.lo) / (R.hi - R.lo) * (ce - fl)         -- remappe toute la plage
        end
        -- Les limites valent pour TOUS les points : Keep edges n'y touche
        -- pas (sinon les bords de chaque segment -- et les segments d'un ou
        -- deux points, nombreux en MPE -- leur échappaient).
        x = clamp(x, 0, 1)
      end
      return x
    end

    -- LES POINTS AUX BORDS DES PAS (designer, 2026-11-21) : sans eux, une
    -- courbe clairsemée ne fait pas de marches. Chaque bord de pas qui
    -- tombe entre deux points du segment en reçoit (deux pour une marche
    -- franche, le glissé pour Glide), sur la courbe d'avant le pattern.
    -- LA RÉSOLUTION (designer, 2026-11-21) : des points sur une grille
    -- musicale (1/16, 1/32...), là où la courbe n'en a pas, entre le premier
    -- et le dernier point du segment ; `ep.res_only` : seulement eux (les
    -- points d'origine retirés, sauf les deux bouts) -- un rééchantillonnage.
    -- Ils lisent la courbe d'avant le pattern, puis pattern, limites.
    local extra = nil
    local edges = amt > 0 and ep.edges
    local res = ep and ep.res
    local only = res and ep.res_only
    local pre = {}
    for k = 1, n do pre[k] = result[k] end
    seg._pre, seg._post, seg._amt = pre, post, amt
    if (edges or res) and n >= 2 then
      local p_first, p_last = events[seg[1]].ppq, events[seg[n]].ppq
      -- Les deux listes (triées) fusionnées par ppq.
      local cand = {}
      local la, lb = edges and ep.edges(p_first, p_last) or {}, res and ep.res(p_first, p_last) or {}
      local ia, ib = 1, 1
      while ia <= #la or ib <= #lb do
        local a, b = la[ia], lb[ib]
        if a and (not b or a.ppq <= b.ppq) then cand[#cand + 1] = a; ia = ia + 1
        else cand[#cand + 1] = b; ib = ib + 1 end
      end
      local k = 1
      for _, ed in ipairs(cand) do
        while k < n - 1 and events[seg[k + 1]].ppq <= ed.ppq do k = k + 1 end
        local ea, eb = events[seg[k]], events[seg[k + 1]]
        local last = extra and extra[#extra].ppq or -math.huge   -- jamais deux sur le même tick
        local inside = only and (ed.ppq > p_first and ed.ppq < p_last) or (ed.ppq > ea.ppq and ed.ppq < eb.ppq)
        if inside and ed.ppq > last then
          local f = eb.time > ea.time and clamp((ed.t - ea.time) / (eb.time - ea.time), 0, 1) or 0
          local w = ed.w
          if w == nil and amt > 0 then w = ep.at(ed) end   -- un point de la grille : son pas
          local x = post(pre[k] + (pre[k + 1] - pre[k]) * f, ed.t, w, ed.ppq + 0.5)
          extra = extra or {}
          extra[#extra + 1] = { k = k, ppq = ed.ppq, t = ed.t, v = x, from = ea }
        end
      end
    end

    for k, idx in ipairs(seg) do
      result[k] = post(result[k], t[k], amt > 0 and ep.at(events[idx]) or nil, idx)
    end

    local keep = (tol > 0 and n >= 3) and thin(t, result, tol) or nil
    seg.t, seg.out, seg.keep, seg.extra, seg.only = t, result, keep, extra, only
    for j, x in ipairs(extra or {}) do
      -- Le message et le muet de son voisin d'avant ; la forme aussi, sauf
      -- bézier (sa tension appartient au voisin) : linéaire.
      local fl = x.from.flags
      local shape = fl & 0xF0
      added[#added + 1] = { ppq = x.ppq, ord = x.from.i + j / (#extra + 1), synth = true,
                            flags = (fl & 0x0F) | (shape == 0x50 and 0x10 or shape),
                            msg = write_value(x.from.kind, x.from.msg, x.v) }
    end
    for k, idx in ipairs(seg) do
      if (keep and not keep[k]) or (only and k > 1 and k < n) then
        drop[idx] = true
      else
        values[idx] = result[k]
        out_count = out_count + 1
        if keep then linear[idx] = true end
      end
    end
  end

  -- LES TROUS (designer, 2026-11-21) : une courbe clairsemée (des points à
  -- plus de 250 ms) est coupée en segments d'un point -- rien entre eux à
  -- remplir. Across gaps : la grille (et les bords des pas) comble aussi
  -- le trou entre deux segments de la même courbe, en ligne droite de l'un
  -- à l'autre.
  if ep and ep.gaps then
    for _, B in ipairs(snap.segments) do
      local A = B.after_gap
      if A and A._pre and B._pre then
        local ea, eb = events[A[#A]], events[B[1]]
        local amt = A._amt
        local la = (amt > 0 and ep.edges) and ep.edges(ea.ppq, eb.ppq) or {}
        local lb = ep.res and ep.res(ea.ppq, eb.ppq) or {}
        local cand, ia, ib = {}, 1, 1
        while ia <= #la or ib <= #lb do
          local a, b = la[ia], lb[ib]
          if a and (not b or a.ppq <= b.ppq) then cand[#cand + 1] = a; ia = ia + 1
          else cand[#cand + 1] = b; ib = ib + 1 end
        end
        local va, vb = A._pre[#A], B._pre[1]
        local last, got = -math.huge, {}
        for _, ed in ipairs(cand) do
          if ed.ppq > last then
            last = ed.ppq
            local f = eb.time > ea.time and clamp((ed.t - ea.time) / (eb.time - ea.time), 0, 1) or 0
            local w = ed.w
            if w == nil and amt > 0 then w = ep.at(ed) end
            got[#got + 1] = { t = ed.t, ppq = ed.ppq, v = A._post(va + (vb - va) * f, ed.t, w, ed.ppq + 0.5) }
          end
        end
        A.extra = A.extra or {}
        for j, x in ipairs(got) do
          A.extra[#A.extra + 1] = x
          local fl = ea.flags
          local shape = fl & 0xF0
          added[#added + 1] = { ppq = x.ppq, ord = ea.i + j / (#got + 1), synth = true,
                                flags = (fl & 0x0F) | (shape == 0x50 and 0x10 or shape),
                                msg = write_value(ea.kind, ea.msg, x.v) }
        end
      end
    end
  end

  snap.out_count, snap.added = out_count, #added
  -- Les points ajoutés glissés à leur place (ppq, puis l'ordre d'origine).
  local list = events
  if #added > 0 then
    list = {}
    for i, e in ipairs(events) do list[i] = e; e.ord = i end
    for _, a in ipairs(added) do list[#list + 1] = a end
    table.sort(list, function(a, b)
      if a.ppq ~= b.ppq then return a.ppq < b.ppq end
      return a.ord < b.ord
    end)
  end
  return build_buffer(list,
    function(_, e)
      if e.synth then return e.msg end
      local i = e.i
      if drop[i] or (e.bz_of and (drop[e.bz_of] or linear[e.bz_of])) then return nil end
      if values[i] then return write_value(e.kind, e.msg, values[i]) end
      return e.msg
    end,
    function(_, e)
      if not e.synth and linear[e.i] then return (e.flags & 0x0F) | 0x10 end
      return e.flags
    end)
end

----------------------------------------------------------------------------
-- Velocity : métrique, capture et traitement
----------------------------------------------------------------------------

-- Les groupes d'une mesure, en unités de la signature : 4/4 = 2+2,
-- 6/8 = 3+3 (composé), 5/4 = 3+2, 7/8 = 2+2+3...
local function groups_of(num, denom)
  local g = {}
  if denom >= 8 and num > 3 and num % 3 == 0 then
    for _ = 1, num // 3 do g[#g + 1] = 3 end
    return g, true
  end
  if num % 2 == 0 then
    for _ = 1, num // 2 do g[#g + 1] = 2 end
  elseif num <= 3 then
    g[1] = num
  elseif num == 5 then
    g = { 3, 2 }
  else
    for _ = 1, (num - 3) // 2 do g[#g + 1] = 2 end
    g[#g + 1] = 3
  end
  return g, false
end

local function groups_label(num, denom)
  local g = groups_of(num, denom)
  if #g < 2 then return string.format('%d/%d', num, denom) end
  local parts = {}
  for i, n in ipairs(g) do parts[i] = tostring(n) end
  return string.format('%d/%d  (%s)', num, denom, table.concat(parts, '+'))
end

-- Le niveau métrique d'une position `u` (en temps de la signature depuis le
-- début de la mesure), avec une tolérance pour le jeu live.
local function metric_level(u, num, denom)
  local groups, compound = groups_of(num, denom)
  local function near(x, step, tol)
    local r = x / step
    return math.abs(r - math.floor(r + 0.5)) * step < tol
  end
  u = u % num
  if u < 0.08 or num - u < 0.08 then return 'bar' end
  local c = 0
  for i = 1, #groups - 1 do
    c = c + groups[i]
    if math.abs(u - c) < 0.08 then return 'group' end
  end
  if near(u, 1, 0.08) then return compound and 'off' or 'beat' end
  if near(u, 0.5, 0.06) then return compound and 'sub' or 'off' end
  if near(u, 0.25, 0.04) then return compound and 'fine' or 'sub' end
  return 'fine'
end

-- Les styles : le poids (0..1) de chaque niveau, entre Low et High.
local STYLES = {
  { name = 'Downbeat', w = { bar = 1.0,  group = 0.8,  beat = 0.6,  off = 0.4, sub = 0.25, fine = 0.15 },
    tip = 'Accents the strong beats: the first of the bar most, then the start of each group (beat 3 in 4/4, 4 in 6/8), then the beats, then the offbeats.' },
  { name = 'Backbeat', w = { bar = 0.75, group = 0.7,  beat = 1.0,  off = 0.4, sub = 0.25, fine = 0.15 },
    tip = 'Accents the beats between the strong ones: 2 and 4 in 4/4.' },
  { name = 'Offbeat',  w = { bar = 0.55, group = 0.5,  beat = 0.5,  off = 1.0, sub = 0.3,  fine = 0.2 },
    tip = 'Accents the offbeats (the "and" between the beats).' },
  { name = 'Flat',     w = { bar = 0.7,  group = 0.7,  beat = 0.7,  off = 0.7, sub = 0.7,  fine = 0.7 },
    tip = 'No accent: every note at the same level. With Vary, a plain humanize.' },
  { name = 'Custom', custom = true,
    tip = 'Your own accent pattern, edited in its window: Euclidean circles (as the rhythm generator of the Pattern tab), each with its level, and a row of steps to draw by hand.\nClick again: open / close the window.' },
}

-- LE PATTERN DE VÉLOCITÉ À SOI, le style Custom (designer, 2026-11-17) :
-- comme le générateur de rythme du Pattern, jusqu'à 4 CERCLES euclidiens
-- (Pulse, Step, Rotation) qui font un tour par CYCLE (temps, mesure, 2 / 4
-- mesures). Ils donnent une RANGÉE DE PAS -- autant que le PPCM de leurs
-- steps (64 au plus) -- éditable à la main (régénérée quand un cercle
-- change).
-- DU GROOVE À LA VÉLOCITÉ (designer, 2026-11-17) : chaque cercle VOTE pour
-- les pas qu'il frappe, avec son WEIGHT. Le niveau d'un pas : la somme des
-- votes reçus sur la somme de tous les poids. Là où tous les cercles
-- tombent ensemble, l'accent (High) ; là où un seul frappe, entre deux ;
-- là où aucun, Low (les notes fantômes). Un cercle seul : ses coups à
-- High, le reste à Low. Une note prend le
-- niveau du pas le plus proche de sa place dans le cycle, les cycles de
-- plusieurs mesures partant de la mesure de la première note.
-- Une table : la limite des 200 locales du chunk.
local VPAT = {
  MAX_CIRCLES = 4, MAX_STEPS = 64,
  CYCLES = {
    { label = 'Cycle: 1 beat', beats = 1, tip = 'The pattern repeats on every beat.' },
    { label = 'Cycle: 1 bar', bars = 1, tip = 'The pattern repeats on every bar.' },
    { label = 'Cycle: 2 bars', bars = 2, tip = 'The pattern lasts 2 bars, from the bar of the first note.' },
    { label = 'Cycle: 4 bars', bars = 4, tip = 'The pattern lasts 4 bars, from the bar of the first note.' },
  },
  LEVELS = { 1.0, 1.0, 1.0, 1.0 },    -- le Weight d'un cercle neuf : une voix chacun
  ui = { sel = 1, open = false },     -- le cercle choisi ; la fenêtre est-elle ouverte ?
  env_ui = { sel = 1, open = false }, -- de même, pour le pattern des Envelopes
}

-- Le motif d'un cercle : hits[i] (0..n-1). Euclidien (Bjorklund) ; la
-- rotation avance les coups dans le sens des aiguilles, comme Tessera.
function VPAT.hits(c)
  local n = clamp(math.floor(c.steps), 1, 64)
  local k = clamp(math.floor(c.pulses), 0, n)
  local r = math.floor(c.rot) % n
  local hits = {}
  if k > 0 then
    for j = 0, n - 1 do
      if (j * k) % n < k then hits[(j + r) % n] = true end
    end
  end
  return hits, n
end

-- La rangée de pas, depuis les cercles.
function VPAT.generate(v)
  local function gcd(a, b) while b ~= 0 do a, b = b, a % b end return a end
  local L = 1
  for _, c in ipairs(v.circles) do
    if c.pulses > 0 then
      local n = clamp(math.floor(c.steps), 1, 64)
      local l2 = L // gcd(L, n) * n
      if l2 <= VPAT.MAX_STEPS then L = l2 end   -- au-delà : ce cercle est arrondi
    end
  end
  local levels, total = {}, 0
  for s = 1, L do levels[s] = 0 end
  for _, c in ipairs(v.circles) do
    if c.pulses > 0 then
      local wt = c.level or 1
      total = total + wt
      local hits, n = VPAT.hits(c)
      local got = {}                      -- un vote par pas, même arrondi
      for i in pairs(hits) do got[math.floor(i * L / n + 0.5) % L + 1] = true end
      for s in pairs(got) do levels[s] = levels[s] + wt end
    end
  end
  for s = 1, L do levels[s] = total > 0 and math.min(1, levels[s] / total) or 0 end
  v.levels = levels
end

-- Au départ : les temps (deux votes) à High, les croches (un vote) entre
-- deux, les doubles à Low.
function VPAT.default()
  local v = { cycle = 2, circles = { { pulses = 4, steps = 16, rot = 0, level = 1.0 },
                                     { pulses = 8, steps = 16, rot = 0, level = 1.0 } } }
  VPAT.generate(v)
  return v
end

-- LES ACCENTS HABITUELS par signature (designer, 2026-11-17) : un niveau
-- par pas, sur une mesure, écrit en chiffres (9 = High, 0 = Low), en
-- croches sauf mention. Ils remplacent la rangée de pas (pas les cercles :
-- quatre cercles ne font ni un 2+2+3 ni une hiérarchie temps fort / temps
-- / croche) ; un cercle touché régénère la rangée depuis les cercles.
VPAT.ACCENTS = {
  { sig = '4/4', items = {
    { 'Downbeat', '9 2 5 2 7 2 5 2', 'Beat 1 strongest, then 3, then 2 and 4, eighths light.' },
    { 'Backbeat (rock, pop)', '6 2 9 2 6 2 9 2', 'Beats 2 and 4 on top, as a snare would.' },
    { 'Offbeat (ska, reggae)', '3 9 3 9 3 9 3 9', 'The "and" of every beat.' },
    { 'Four on the floor', '9 3 9 3 9 3 9 3', 'Every beat even, eighths light.' },
    { 'Tresillo 3+3+2', '9 2 2 9 2 2 9 2', 'The Cuban / Latin 3+3+2 grouping.' },
    { 'Son clave 3-2 (16ths)', '9 2 2 9 2 2 9 2 2 2 9 2 9 2 2 2', 'The son clave, 3 side first, in sixteenths.' },
    { 'Sixteenths with ghosts', '9 1 3 1 6 1 3 1 8 1 3 1 6 1 3 1', 'Funk: beats on top, "e" and "a" as ghost notes.' },
  } },
  { sig = '3/4', items = {
    { 'Waltz', '9 2 4 2 4 2', 'Strong 1, light 2 and 3.' },
    { 'Viennese waltz (early 2)', '9 2 6 2 4 2', 'Beat 2 pushed, as Viennese players do.' },
    { 'Mazurka (accent on 2)', '6 2 9 2 4 2', 'The accent moves to beat 2.' },
    { 'Mazurka (accent on 3)', '6 2 4 2 9 2', 'The accent moves to beat 3.' },
    { 'Hemiola (2 x 3 eighths)', '9 2 2 7 2 2', 'The bar heard in two: 6/8 inside 3/4.' },
  } },
  { sig = '6/8', items = {
    { 'Compound duple (jig)', '9 3 3 7 3 3', 'Two dotted quarters: 1 strongest, 4 next, eighths light.' },
    { 'Waltz feel (one per bar)', '9 3 3 4 3 3', 'One big beat per bar, the 4 hardly marked.' },
    { 'Tarantella (long-short)', '9 2 6 8 2 6', 'The galloping long-short of each group.' },
    { 'Hemiola (3 quarters)', '9 2 7 2 7 2', 'The bar heard in three: 3/4 inside 6/8.' },
    { 'African bell (16ths)', '9 0 6 0 6 7 0 7 0 6 0 6', 'The 7-stroke bell over 12 sixteenths, E(7,12).' },
  } },
  { sig = '9/8', items = {
    { 'Compound triple (slip jig)', '9 3 3 7 3 3 7 3 3', 'Three dotted quarters, the first strongest.' },
    { 'Aksak 2+2+2+3', '9 3 7 3 7 3 7 3 3', 'The Turkish / Balkan 9/8.' },
  } },
  { sig = '12/8', items = {
    { 'Shuffle, slow blues', '9 2 4 7 2 4 8 2 4 7 2 4', 'Four dotted quarters, the triplet feel of a slow blues.' },
    { 'Backbeat 12/8', '6 2 3 9 2 3 6 2 3 9 2 3', 'Beats 2 and 4 on top, triplet feel.' },
  } },
  { sig = '2/4', items = {
    { 'Polka, march', '9 3 6 3', 'Strong 1, lighter 2.' },
    { 'Offbeat polka', '5 9 5 9', 'The "and" on top (oom-PAH).' },
  } },
  { sig = '5/4', items = {
    { '3+2', '9 2 5 2 5 2 7 2 5 2', 'Groups of 3 and 2 beats.' },
    { '2+3', '9 2 5 2 7 2 5 2 5 2', 'Groups of 2 and 3 beats.' },
  } },
  { sig = '5/8', items = {
    { '3+2', '9 3 3 7 3', 'Groups of 3 and 2 eighths.' },
    { '2+3', '9 3 7 3 3', 'Groups of 2 and 3 eighths.' },
  } },
  { sig = '7/8', items = {
    { '2+2+3', '9 3 7 3 7 3 3', 'The Balkan 7/8 (rachenitsa).' },
    { '3+2+2', '9 3 3 7 3 7 3', 'The Greek 7/8 (kalamatianos).' },
    { '2+2+3, last group strong', '7 3 6 3 9 3 3', 'The long group at the end on top.' },
  } },
}

function VPAT.apply_accents(v, digits)
  local levels = {}
  for d in digits:gmatch('%d') do levels[#levels + 1] = tonumber(d) / 9 end
  v.levels, v.cycle = levels, 2
end

-- La place d'une note dans le cycle (0..1).
function VPAT.pos(v, note)
  local cy = VPAT.CYCLES[v.cycle] or VPAT.CYCLES[2]
  if cy.beats then return (note.u % cy.beats) / cy.beats end
  return ((note.bar % cy.bars) * note.num + note.u % note.num) / (cy.bars * note.num)
end

-- Le niveau (0..1) d'une note : le pas le plus proche de sa place dans le cycle.
function VPAT.weight(v, note)
  local N = #v.levels
  if N == 0 then return 0 end
  return v.levels[math.floor(VPAT.pos(v, note) * N + 0.5) % N + 1] or 0
end

-- POUR UNE ENVELOPPE (designer, 2026-11-21) : un pas DURE de son début au
-- suivant (pas le plus proche comme une note) -- un gate. GLIDE (0..1) : la
-- fin du pas glisse vers le niveau du suivant (en cosinus) ; 0 = marches
-- franches, 1 = une onde douce de pas en pas.
-- `vary(occ, level)` (option) : le niveau d'un pas, retouché pour sa
-- n-ième occurrence dans la sélection (Vary : chaque répétition du pas a
-- son tirage).
function VPAT.level_at(v, note, glide, vary)
  local N = #v.levels
  if N == 0 then return 0 end
  local x = VPAT.pos(v, note) * N
  local i = math.floor(x) % N
  local occ = vary and (VPAT.cycle_index(v, note) * N + i) or 0
  local a = v.levels[i + 1] or 0
  if vary then a = vary(occ, a) end
  local g = glide or 0
  local f = x - math.floor(x)
  if g <= 1e-6 or f < 1 - g then return a end
  local b = v.levels[(i + 1) % N + 1] or 0
  if vary then b = vary(occ + 1, b) end
  local s = (f - (1 - g)) / g
  return a + (b - a) * (1 - math.cos(math.pi * s)) * 0.5
end

-- Le numéro du cycle où tombe la note, depuis la mesure de la première.
function VPAT.cycle_index(v, note)
  local cy = VPAT.CYCLES[v.cycle] or VPAT.CYCLES[2]
  if cy.beats then return note.bar * math.ceil(note.num / cy.beats) + math.floor(note.u / cy.beats) end
  return note.bar // cy.bars
end

-- LES PAS SUR LA MESURE (designer, 2026-11-17) : 16 pas sur une mesure de
-- 6/8 tombent entre les croches, et les notes avec. Les Steps qui suivent
-- la mesure : ses temps (de la signature) ×1, ×2, ×4 sur le cycle.
function VPAT.meter_steps(v, num)
  local cy = VPAT.CYCLES[v.cycle] or VPAT.CYCLES[2]
  local units = cy.beats and 1 or num * cy.bars
  local out = {}
  for _, k in ipairs(cy.beats and { 1, 2, 3, 4, 6, 8 } or { 1, 2, 4 }) do
    if units * k <= 64 then out[#out + 1] = units * k end
  end
  return out
end

-- Chaque cercle ramené au nombre de pas de la mesure le plus proche ; ses
-- coups et sa rotation à l'échelle.
function VPAT.fit_meter(v, num)
  local cands = VPAT.meter_steps(v, num)
  for _, c in ipairs(v.circles) do
    local best = cands[1]
    for _, n in ipairs(cands) do
      if math.abs(n - c.steps) < math.abs(best - c.steps) then best = n end
    end
    if best and best ~= c.steps then
      c.pulses = clamp(math.floor(c.pulses * best / c.steps + 0.5), c.pulses > 0 and 1 or 0, best)
      c.rot = math.floor(c.rot * best / c.steps + 0.5) % best
      c.steps = best
    end
  end
  VPAT.generate(v)
end

-- Texte d'ExtState : "cycle|pulses,steps,rot,level;...|niveau,niveau,...".
function VPAT.to_text(v)
  local cs, lv = {}, {}
  for _, c in ipairs(v.circles) do
    cs[#cs + 1] = string.format('%d,%d,%d,%.3f', c.pulses, c.steps, c.rot, c.level or 1)
  end
  for i, x in ipairs(v.levels) do lv[i] = string.format('%.3f', x) end
  return table.concat({ v.cycle, table.concat(cs, ';'), table.concat(lv, ',') }, '|')
end

function VPAT.from_text(s)
  local f = {}
  for field in ((s or '') .. '|'):gmatch('([^|]*)|') do f[#f + 1] = field end
  local circles = {}
  for k, n, r, l in (f[2] or ''):gmatch('(%d+),(%d+),(%d+),([%d%.]+)') do
    n = clamp(tonumber(n), 1, 64)
    circles[#circles + 1] = { pulses = clamp(tonumber(k), 0, n), steps = n, rot = clamp(tonumber(r), 0, n - 1),
                              level = clamp(tonumber(l) or 1, 0, 1) }
    if #circles == VPAT.MAX_CIRCLES then break end
  end
  if #circles == 0 then return VPAT.default() end
  local v = { cycle = clamp(math.floor(tonumber(f[1]) or 2), 1, #VPAT.CYCLES), circles = circles }
  local levels = {}
  for x in (f[3] or ''):gmatch('[%d%.]+') do levels[#levels + 1] = clamp(tonumber(x) or 0, 0, 1) end
  if #levels > 0 and #levels <= VPAT.MAX_STEPS then v.levels = levels else VPAT.generate(v) end
  return v
end

-- La grille des mesures entre t0 et t1 : { t, level = 2 mesure / 1 groupe / 0 temps }.
local function bar_grid(t0, t1)
  local grid = {}
  local qn_end = reaper.TimeMap2_timeToQN(0, t1)
  local _, qs = reaper.TimeMap_QNToMeasures(0, reaper.TimeMap2_timeToQN(0, t0))
  local guard = 0
  while qs <= qn_end + 1e-9 and guard < 4000 do
    guard = guard + 1
    local num, denom = reaper.TimeMap_GetTimeSigAtTime(0, reaper.TimeMap2_QNToTime(0, qs) + 1e-6)
    local _, ms, me = reaper.TimeMap_QNToMeasures(0, qs + 1e-6)
    local step = 4 / denom
    local starts, c = { [0] = true }, 0
    local groups = groups_of(num, denom)
    for i = 1, #groups - 1 do c = c + groups[i]; starts[c] = true end
    for b = 0, num - 1 do
      local q = ms + b * step
      if q < me - 1e-9 then
        grid[#grid + 1] = { t = reaper.TimeMap2_QNToTime(0, q),
                            level = b == 0 and 2 or (starts[b] and 1 or 0) }
      end
    end
    if me <= qs + 1e-9 then break end
    qs = me
  end
  return grid
end

local function capture_vel(take, buf)
  local events = parse_events(buf)
  local notes = {}
  local sig = nil
  for i, e in ipairs(events) do
    local st = e.msg:byte(1) or 0
    if e.flags & 1 == 1 and st & 0xF0 == 0x90 and #e.msg >= 3 and e.msg:byte(3) > 0 then
      local time = reaper.MIDI_GetProjTimeFromPPQPos(take, e.ppq)
      local qn = reaper.MIDI_GetProjQNFromPPQPos(take, e.ppq)
      local num, denom = reaper.TimeMap_GetTimeSigAtTime(0, time)
      local bar, qs = reaper.TimeMap_QNToMeasures(0, qn)
      local u = (qn - qs) * denom / 4
      -- u, bar, num : la place de la note, pour le pattern Custom.
      notes[#notes + 1] = { idx = i, time = time, vel = e.msg:byte(3), chan = st & 0x0F,
                            level = metric_level(u, num, denom), u = u, bar = bar, num = num, denom = denom }
      sig = sig or groups_label(num, denom)
    end
  end
  local vs = { take = take, buf = buf, events = events, notes = notes, sig = sig }
  -- Les mesures comptées depuis celle de la première note.
  local bar0 = math.huge
  for _, n in ipairs(notes) do bar0 = math.min(bar0, n.bar) end
  for _, n in ipairs(notes) do n.bar = n.bar - bar0 end
  if #notes > 0 then
    vs.t0, vs.t1 = notes[1].time, notes[#notes].time
    for _, n in ipairs(notes) do
      vs.t0, vs.t1 = math.min(vs.t0, n.time), math.max(vs.t1, n.time)
    end
    if vs.t1 - vs.t0 < 1e-3 then vs.t1 = vs.t0 + 1e-3 end
    vs.grid = bar_grid(vs.t0, vs.t1)
  end
  return vs
end

-- Pattern, Range, Offset, forme, variation ; remplit note.out (1..127).
local function render_vel(vs, vp, nodes)
  local notes = vs.notes
  local style = STYLES[vp.style] or STYLES[1]
  local p, sum = {}, 0
  for k, note in ipairs(notes) do
    local v0 = note.vel / 127
    local w = style.custom and VPAT.weight(vp.vpat, note) or style.w[note.level]
    local target = (vp.low + (vp.high - vp.low) * w) / 127
    p[k] = v0 + (target - v0) * vp.pattern
    sum = sum + p[k]
  end
  local mean = #notes > 0 and sum / #notes or 0
  local range = vp.range * 2
  local off = (vp.offset - 0.5) * 2 * MAX_OFFSET / 127
  vs.base = clamp(mean + off, 0, 1)
  local f = (not shape_is_flat(nodes)) and make_interp(nodes) or nil
  local vary = vp.variation * MAX_VARY / 127
  local out_by_idx = {}
  for k, note in ipairs(notes) do
    local q = mean + (p[k] - mean) * range + off
    if f then q = q + f(note.time) end
    q = q + rnd(vp.seed, k) * vary
    -- Le calcul, puis la retouche à la main (un écart) par-dessus.
    note.auto = clamp(math.floor(q * 127 + 0.5), 1, 127)
    note.out = clamp(note.auto + (note.hand or 0), 1, 127)
    out_by_idx[note.idx] = note.out
  end
  return build_buffer(vs.events,
    function(i, e)
      local v = out_by_idx[i]
      if v then return string.char(e.msg:byte(1), e.msg:byte(2), v) .. e.msg:sub(4) end
      return e.msg
    end,
    function(_, e) return e.flags end)
end

----------------------------------------------------------------------------
-- Auto channel
----------------------------------------------------------------------------

local auto = { last_channel = -1, last_time = -math.huge }
local HAS_SWS = reaper.BR_GetMouseCursorContext ~= nil

local function lane_msg_type(lane_id)
  if not lane_id then return nil end
  if lane_id >= 0 and lane_id <= 127 then return 0xB0 end
  if lane_id == 0x201 then return 0xE0 end
  if lane_id == 0x203 then return 0xD0 end
  if lane_id == 0x202 then return 0xC0 end
  return nil
end

local function auto_channel_tick()
  local me = reaper.MIDIEditor_GetActive()
  if not me then return end
  local take = reaper.MIDIEditor_GetTake(me)
  if not take or not reaper.ValidatePtr(take, 'MediaItem_Take*') then return end
  local window, segment = reaper.BR_GetMouseCursorContext()
  if window ~= 'midi_editor' or segment ~= 'cc_lane' then return end
  local _, _, _, lane_id, _, cc_lane = reaper.BR_GetMouseCursorContext_MIDI()
  if not cc_lane or cc_lane < 0 then return end
  local time_pos = reaper.BR_GetMouseCursorContext_Position()
  if math.abs(time_pos - auto.last_time) < 0.002 then return end
  auto.last_time = time_pos
  -- En train de dessiner : on ne switch pas.
  if reaper.JS_Mouse_GetState and (reaper.JS_Mouse_GetState(1) & 1) == 1 then return end

  local msg_type = lane_msg_type(lane_id)
  if not msg_type then return end
  local dist = {}
  local i = 0
  while true do
    local ok, _, _, ppq, chanmsg, chan, msg2 = reaper.MIDI_GetCC(take, i)
    if not ok then break end
    if chanmsg == msg_type and (msg_type ~= 0xB0 or msg2 == lane_id) then
      local d = math.abs(reaper.MIDI_GetProjTimeFromPPQPos(take, ppq) - time_pos)
      if d < SEARCH_RADIUS and (not dist[chan] or d < dist[chan]) then dist[chan] = d end
    end
    i = i + 1
  end

  local best, best_d = nil, math.huge
  for ch, d in pairs(dist) do
    if d < best_d then best, best_d = ch, d end
  end
  if not best then return end
  if auto.last_channel >= 0 and best ~= auto.last_channel then
    if best_d >= (dist[auto.last_channel] or math.huge) - HYSTERESIS then best = auto.last_channel end
  end
  if best ~= auto.last_channel then
    auto.last_channel = best
    reaper.MIDIEditor_OnCommand(me, CHAN_ACTION_BASE + best)
  end
end

----------------------------------------------------------------------------
-- État
----------------------------------------------------------------------------

----------------------------------------------------------------------------
-- Pattern : un MOUVEMENT, joué avec l'harmonie déjà écrite
----------------------------------------------------------------------------
--
-- Le but (designer, 2026-11-15) : changer la FORME d'accords ou de mélodies
-- déjà écrits sans les rejouer, en écrivant un mouvement et pas des notes.
--
-- Un PATTERN, c'est :
--   * un RYTHME : des notes { step, len } sur une grille (`grid`, `bars`
--     mesures) -- quand ça joue, et combien de temps ;
--   * un MOUVEMENT : une courbe { t, v } (t et v de 0 à 1), dessinée comme les
--     limites de l'onglet Envelopes -- où ça va, en haut ou en bas.
--
-- Appliquer : la sélection est découpée en FENÊTRES successives de la
-- longueur du pattern qui leur revient dans la SÉQUENCE ("A B", "A A B
-- A"...), alignées sur la mesure de la première note. L'HARMONIE d'une
-- fenêtre : les notes sélectionnées qui y SONNENT (une fenêtre vide reprend
-- la précédente). Elle forme une ÉCHELLE, de sa note la plus grave à la plus
-- aiguë, prolongée de `range` octave(s) au-dessus. À chaque note du rythme,
-- la hauteur de la courbe désigne un barreau de l'échelle : bas = la note la
-- plus grave, haut = le dernier barreau. Le résultat n'a donc QUE des notes
-- de l'harmonie (ou leurs octaves) ; chacune garde la vélocité et le channel
-- de la note qu'elle reprend.
--
-- Les notes de la fenêtre que le pattern ne joue pas (LEFTOVERS) : laissées
-- en place, intercalées dans les pas libres du rythme, ou retirées.

-- Une fermeture : seules sortent les quatorze valeurs utilisées ailleurs
-- (la limite de 200 locales du corps principal).
local PAT_GRIDS, PAT_LEFTOVER, PAT_HARMONY, new_pattern, patterns_to_text, patterns_from_text,
      pattern_steps, capture_pat, window_end, window_harmony, ladder_at, learn_pattern,
      render_pat, note_name, PAT_POLISH = (function()

local PAT_GRIDS = {
  { label = '1/4',   qn = 1 },
  { label = '1/8',   qn = 0.5 },
  { label = '1/16',  qn = 0.25 },
  { label = '1/32',  qn = 0.125 },
  { label = '1/8 T', qn = 1 / 3 },
  { label = '1/16 T', qn = 1 / 6 },
  -- Ajoutés en v3.4, À LA SUITE : les patterns sauvegardés gardent l'index
  -- de leur grille. L'ordre du menu est PAT_GRID_ORDER.
  { label = '1/1',    qn = 4 },
  { label = '1/2',    qn = 2 },
  { label = '1/64',   qn = 0.0625 },
  { label = '1/4 T',  qn = 2 / 3 },
  { label = '1/32 T', qn = 1 / 12 },
  { label = '1/4 .',  qn = 1.5 },
  { label = '1/8 .',  qn = 0.75 },
  { label = '1/16 .', qn = 0.375 },
}

local STD_GRIDS = #PAT_GRIDS   -- au-delà : grilles créées pour un cercle (1/5, 1/7...)

-- L'index de la grille de `qn` noires ; une grille qui n'existe pas encore
-- est ajoutée (nommée en fraction de ronde : 4/7 de noire -> "1/7").
local function grid_for_qn(qn)
  for i, g in ipairs(PAT_GRIDS) do
    if math.abs(g.qn - qn) < 1e-7 then return i end
  end
  local n = 4 / qn
  local label = math.abs(n - math.floor(n + 0.5)) < 1e-6 and ('1/' .. math.floor(n + 0.5))
                or string.format('%.3g qn', qn)
  PAT_GRIDS[#PAT_GRIDS + 1] = { label = label, qn = qn, custom = true }
  return #PAT_GRIDS
end

-- LE POOL est local (designer, 2026-11-16) : les notes sélectionnées qui
-- sonnent dans la mesure (ou le bloc de mesures) de chaque pas du rythme.
-- La courbe est mise à l'échelle de CE pool -- bas = sa note la plus grave,
-- haut = la plus aiguë -- sans aucune hauteur ajoutée ; une même note peut
-- revenir. Le mouvement suit ainsi les changements d'accord.
local PAT_HARMONY = {
  { bars = 1, label = 'Every bar', tip = 'The pool of each step is the selected notes sounding in its bar: the movement follows the chord changes bar by bar.' },
  { bars = 2, label = 'Every 2 bars', tip = 'The pool of each step is the selected notes sounding in its 2-bar block.' },
  { bars = 4, label = 'Every 4 bars', tip = 'The pool of each step is the selected notes sounding in its 4-bar block.' },
  { bars = 0, label = 'Whole pattern', tip = 'One pool for each repetition of the pattern: every selected note sounding in it.' },
}

-- Ce que deviennent les notes de la fenêtre que le pattern ne joue pas.
local PAT_LEFTOVER = {
  { key = 'keep', label = 'Keep in place',
    tip = 'The notes the pattern does not play stay where they are (a melody over the chords, an extra note...).' },
  { key = 'interleave', label = 'Interleave',
    tip = 'The notes the pattern does not play fill the free steps of the rhythm, in the order they were played. Those that do not fit stay in place.' },
  { key = 'remove', label = 'Remove',
    tip = 'Only the pattern is left.' },
}

local NOTE_NAMES = { 'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B' }
local function note_name(pitch)
  return NOTE_NAMES[(pitch % 12) + 1] .. tostring(pitch // 12 - 1)
end

-- LES LIMITES d'un pattern (comme l'onglet Envelopes) : un plancher et un
-- plafond dessinés sur la courbe (0..1 = bas..haut du pool), en Rescale
-- (la courbe est ramenée entre eux) ou Clip (seul ce qui dépasse est
-- écrêté). Par défaut 0 et 1 : rien ne bouge.
local function pat_default_limits(op)
  local R = default_limits({ t0 = 0, t1 = 1, lo = 0, hi = 1 })
  R.op = op == 'clamp' and 'clamp' or 'scale'
  return R
end

-- La hauteur de courbe `v` à `t`, passée par les limites.
local function limit_v(R, t, v)
  if not R or limits_are_flat(R) then return v end
  local fl, ce = poly_at(R.floor, t), poly_at(R.ceil, t)
  if ce < fl then fl, ce = ce, fl end
  if R.op == 'clamp' then return clamp(clamp(v, fl, ce), 0, 1) end
  return clamp(fl + v * (ce - fl), 0, 1)
end

local function new_pattern(name)
  -- cycles : la courbe (un cycle, t 0..1) répétée ×N sur le pattern.
  return { name = name, bars = 1, grid = 2, range = 2, rhythm = {}, cycles = 1,
           motion = { { t = 0, v = 0 }, { t = 1, v = 0 } }, limits = pat_default_limits() }
end

-- Le pattern de départ : huit croches, qui montent puis redescendent.
local function default_patterns()
  local a = new_pattern('A')
  for s = 0, 7 do a.rhythm[#a.rhythm + 1] = { step = s, len = 1 } end
  a.motion = { { t = 0, v = 0 }, { t = 0.5, v = 1 }, { t = 1, v = 0 } }
  return { a }
end

-- Texte d'ExtState : un pattern par bloc "#" ; ses champs par "|" : nom,
-- mesures, grille, range, rythme "step,len;...", mouvement "t,v;...",
-- puis (v3.5, facultatifs) plancher "t,v;...", plafond, op des limites.
local function pts_to_text(pts)
  local out = {}
  for _, pt in ipairs(pts) do out[#out + 1] = string.format('%.4f,%.4f', pt.t, pt.v) end
  return table.concat(out, ';')
end
local function pts_from_text(s)
  local pts = {}
  for t, v in (s or ''):gmatch('([%d%.%-]+),([%d%.%-]+)') do
    pts[#pts + 1] = { t = clamp(tonumber(t) or 0, 0, 1), v = tonumber(v) or 0 }
  end
  table.sort(pts, function(a, b) return a.t < b.t end)
  return #pts >= 2 and pts or nil
end

local function patterns_to_text(pats)
  local out = {}
  for _, p in ipairs(pats) do
    local rh = {}
    for _, r in ipairs(p.rhythm) do rh[#rh + 1] = string.format('%d,%d', r.step, r.len) end
    local R = p.limits or pat_default_limits()
    -- Le générateur (cercles "pulses,steps,rot;...", cycle, legato), s'il a servi.
    local g, gc = p.gen, {}
    if g then
      for _, c in ipairs(g.circles) do gc[#gc + 1] = string.format('%d,%d,%d', c.pulses, c.steps, c.rot) end
    end
    out[#out + 1] = table.concat({ p.name, p.bars, p.grid, p.range, table.concat(rh, ';'), pts_to_text(p.motion),
                                   pts_to_text(R.floor), pts_to_text(R.ceil), R.op,
                                   table.concat(gc, ';'), g and g.cycle or '',
                                   g and string.format('%.3f', g.legato or 0) or '',
                                   -- La grille en noires : relit aussi une grille créée (1/7...).
                                   string.format('%.10f', PAT_GRIDS[p.grid].qn),
                                   (g and g.qlen) and '1' or '',
                                   tostring(p.cycles or 1) }, '|')
  end
  return table.concat(out, '#')
end

local function patterns_from_text(s)
  local pats = {}
  for block in (s or ''):gmatch('[^#]+') do
    local f = {}
    for field in (block .. '|'):gmatch('([^|]*)|') do f[#f + 1] = field end
    if f[1] and f[1] ~= '' then
      local p = new_pattern(f[1])
      p.bars = clamp(math.floor(tonumber(f[2]) or 1), 0, 8)   -- 0 : toute la sélection
      p.grid = clamp(math.floor(tonumber(f[3]) or 2), 1, STD_GRIDS)
      local gq = tonumber(f[13])
      if gq and gq > 1e-4 then p.grid = grid_for_qn(gq) end
      for st, ln in (f[5] or ''):gmatch('(%d+),(%d+)') do
        p.rhythm[#p.rhythm + 1] = { step = tonumber(st), len = math.max(1, tonumber(ln)) }
      end
      p.motion = pts_from_text(f[6]) or p.motion
      p.cycles = clamp(math.floor(tonumber(f[15]) or 1), 1, 16)
      p.limits = pat_default_limits(f[9])
      p.limits.floor = pts_from_text(f[7]) or p.limits.floor
      p.limits.ceil = pts_from_text(f[8]) or p.limits.ceil
      local circles = {}
      for k, n, r in (f[10] or ''):gmatch('(%d+),(%d+),(%d+)') do
        circles[#circles + 1] = { pulses = tonumber(k), steps = math.max(1, tonumber(n)), rot = tonumber(r) }
      end
      if #circles > 0 then
        p.gen = { circles = circles, cycle = clamp(math.floor(tonumber(f[11]) or 2), 1, 5),
                  legato = clamp(tonumber(f[12]) or 0, 0, 1), qlen = f[14] == '1' }
      end
      pats[#pats + 1] = p
    end
  end
  if #pats == 0 then return default_patterns() end
  return pats
end

-- La séquence écrite ("A B", "a a b") : les index des patterns nommés ;
-- vide ou sans nom connu : tous, dans l'ordre.
local function parse_sequence(text, pats)
  local by_name, seq = {}, {}
  for i, p in ipairs(pats) do by_name[p.name:upper()] = i end
  for tok in (text or ''):gmatch('%S+') do
    local i = by_name[tok:upper()]
    if i then seq[#seq + 1] = i end
  end
  if #seq == 0 then for i = 1, #pats do seq[i] = i end end
  return seq
end

-- Le nombre de pas d'un pattern : `bars` mesures (à la longueur de mesure
-- de la sélection), ou toute la sélection quand bars = 0. `ps` peut manquer.
local function pattern_steps(p, ps)
  local bar_qn = ps and ps.bar_qn or 4
  local len = p.bars * bar_qn
  if p.bars == 0 then len = (ps and ps.qn0) and (ps.qn_end - ps.qn0) or 4 * bar_qn end
  return math.max(1, math.ceil(len / PAT_GRIDS[p.grid].qn - 1e-6))
end

-- Les notes sélectionnées (note-on et note-off appariés), et tout le reste.
local function capture_pat(take, buf)
  local events = parse_events(buf)
  local notes, open = {}, {}
  local drop = {}   -- index des événements des notes sélectionnées
  local last_on_dropped = nil
  for i, e in ipairs(events) do
    local st = e.msg:byte(1) or 0
    local kind, chan = st & 0xF0, st & 0x0F
    if (kind == 0x90 or kind == 0x80) and #e.msg >= 3 then
      local pitch, vel = e.msg:byte(2), e.msg:byte(3)
      local key = chan * 128 + pitch
      if kind == 0x90 and vel > 0 then
        local n = { on = i, ppq_s = e.ppq, chan = chan, pitch = pitch, vel = vel,
                    selected = e.flags & 1 == 1, flags = e.flags }
        open[key] = open[key] or {}
        table.insert(open[key], n)
        if n.selected then notes[#notes + 1] = n; drop[i] = true end
        last_on_dropped = n.selected and i or nil
      else
        local q = open[key]
        local n = q and table.remove(q, 1)
        if n then
          n.off, n.ppq_e = i, e.ppq
          if n.selected then drop[i] = true end
        end
        last_on_dropped = nil
      end
    elseif last_on_dropped and e.msg:byte(1) == 0xFF and e.ppq == events[last_on_dropped].ppq then
      drop[i] = true   -- la notation attachée à une note retirée
    else
      last_on_dropped = nil
    end
  end

  local ps = { take = take, buf = buf, events = events, notes = {}, drop = drop }
  for _, n in ipairs(notes) do
    if n.ppq_e then
      n.qn_s = reaper.MIDI_GetProjQNFromPPQPos(take, n.ppq_s)
      n.qn_e = reaper.MIDI_GetProjQNFromPPQPos(take, n.ppq_e)
      ps.notes[#ps.notes + 1] = n
    else
      drop[n.on] = nil   -- sans note-off : on n'y touche pas
    end
  end
  -- LES EMPILEMENTS d'origine : les notes sélectionnées qui commencent
  -- ensemble (à un rien près -- un accord joué), deux ou plus.
  ps.groups = {}
  do
    local sorted = {}
    for i, n in ipairs(ps.notes) do sorted[i] = n end
    table.sort(sorted, function(a, b) return a.qn_s < b.qn_s end)
    local cur = nil
    for _, n in ipairs(sorted) do
      if cur and n.qn_s - cur.qn < 0.03 then
        cur.notes[#cur.notes + 1] = n
      else
        cur = { qn = n.qn_s, notes = { n }, keys = {} }
        ps.groups[#ps.groups + 1] = cur
      end
    end
    for i = #ps.groups, 1, -1 do
      if #ps.groups[i].notes < 2 then table.remove(ps.groups, i) end
    end
  end
  if #ps.notes > 0 then
    local qa, qb = math.huge, -math.huge
    for _, n in ipairs(ps.notes) do qa, qb = math.min(qa, n.qn_s), math.max(qb, n.qn_e) end
    local _, ms, me = reaper.TimeMap_QNToMeasures(0, qa + 1e-9)
    -- Une première note à un rien AVANT une barre (jouée, arrondie : 222.9998
    -- pour 223) commence la mesure suivante -- sinon la première fenêtre ne
    -- tient qu'elle, le pool tombe à une note et le pattern part une mesure
    -- trop tôt.
    if me and ms and me > ms and me - qa < 0.05 then
      local _, ms2, me2 = reaper.TimeMap_QNToMeasures(0, me + 1e-6)
      ms, me = me, (me2 and me2 > me) and me2 or nil
    end
    ps.qn0, ps.qn_end = ms, qb
    local num, denom = reaper.TimeMap_GetTimeSigAtTime(0, reaper.TimeMap2_QNToTime(0, ms) + 1e-6)
    ps.num, ps.denom = num, denom
    -- La longueur de la mesure, lue à la même source que les fenêtres ; la
    -- signature en secours.
    ps.bar_qn = (me and ms and me - ms > 0.2) and (me - ms)
             or ((tonumber(num) and tonumber(denom) and denom > 0) and num * 4 / denom or 4)
  else
    ps.bar_qn = 4
  end
  return ps
end

-- La fin de la fenêtre qui commence à `q` et dure `bars` mesures (0 : la
-- fin de la sélection).
local function window_end(ps, q, bars)
  if bars == 0 then return ps.qn_end end
  local we = q
  for _ = 1, bars do
    local _, _, me = reaper.TimeMap_QNToMeasures(0, we + 1e-6)
    if not me or me <= we + 1e-9 then me = we + ps.bar_qn end
    we = me
  end
  return we
end

-- L'harmonie d'une fenêtre : les hauteurs qui y sonnent, de la plus grave à
-- la plus aiguë, chacune avec la note qui la tient le plus longtemps.
local function window_harmony(ps, q, we)
  local by_pitch = {}
  for _, n in ipairs(ps.notes) do
    local overlap = math.min(n.qn_e, we) - math.max(n.qn_s, q)
    -- Un bout de note à cheval sur la barre (jouée un rien tôt ou relâchée
    -- un rien tard) n'entre pas dans le pool de la fenêtre voisine.
    if overlap > math.min(0.05, (n.qn_e - n.qn_s) * 0.5) then
      local cur = by_pitch[n.pitch]
      if not cur or overlap > cur.overlap then by_pitch[n.pitch] = { note = n, overlap = overlap } end
    end
  end
  local pool = {}
  for _, v in pairs(by_pitch) do pool[#pool + 1] = v.note end
  table.sort(pool, function(a, b) return a.pitch < b.pitch end)
  return pool
end

-- L'ÉCHELLE d'une harmonie : ses hauteurs, puis les mêmes `octaves` fois
-- une octave plus haut. Chaque barreau : { pitch, src } -- src, la note
-- d'origine (vélocité, channel).
local function build_ladder(pool, octaves)
  local seen, ladder = {}, {}
  for o = 0, octaves or 0 do
    for _, n in ipairs(pool) do
      local pitch = n.pitch + 12 * o
      if pitch <= 127 and not seen[pitch] then
        seen[pitch] = true
        ladder[#ladder + 1] = { pitch = pitch, src = n }
      end
    end
  end
  table.sort(ladder, function(a, b) return a.pitch < b.pitch end)
  return ladder
end

-- Le barreau qu'une hauteur de courbe (0..1) désigne.
local function rung(ladder, v)
  if #ladder == 0 then return nil end
  return ladder[math.floor(clamp(v, 0, 1) * (#ladder - 1) + 0.5) + 1]
end

-- Les options de l'échelle, posées par l'interface (Fill octaves).
local LADDER_OPTS = { octaves = false }

-- FILL OCTAVES (designer, 2026-11-21) : entre la note la plus grave et la
-- plus aiguë du pool, toutes les hauteurs de ses classes de notes (les
-- mêmes notes, à d'autres octaves) -- un voicing écarté (basse en bas,
-- mélodie en haut) n'a plus de trou au milieu, l'arpège reste lié.
-- L'harmonie ne change pas : aucune classe de note n'est ajoutée. Chaque
-- barreau ajouté prend la note d'origine la plus proche de même classe
-- (vélocité, channel).
local function fill_octaves(pool)
  if #pool < 2 then return build_ladder(pool, 0) end
  local lo, hi = math.huge, -math.huge
  local by_pc = {}
  for _, n in ipairs(pool) do
    lo, hi = math.min(lo, n.pitch), math.max(hi, n.pitch)
    local pc = n.pitch % 12
    by_pc[pc] = by_pc[pc] or {}
    table.insert(by_pc[pc], n)
  end
  local ladder = {}
  for pitch = lo, hi do
    local list = by_pc[pitch % 12]
    if list then
      local best, src = math.huge, nil
      for _, n in ipairs(list) do
        if math.abs(n.pitch - pitch) < best then best, src = math.abs(n.pitch - pitch), n end
      end
      ladder[#ladder + 1] = { pitch = pitch, src = src }
    end
  end
  return ladder
end

-- L'échelle du pas qui tombe à `qn`, dans la fenêtre [q, we) : le pool
-- local -- les notes sélectionnées qui sonnent dans sa mesure (ou son bloc
-- de mesures, ou toute la fenêtre selon `harmony`) -- sans octave ajoutée,
-- sauf avec Fill octaves.
local function ladder_at(ps, q, we, qn, harmony)
  local hb = PAT_HARMONY[harmony] and PAT_HARMONY[harmony].bars or 1
  local hs, he = q, we
  if hb > 0 then
    local _, ms = reaper.TimeMap_QNToMeasures(0, qn + 1e-6)
    hs = ms or qn
    he = window_end(ps, hs, hb)
  end
  local pool = window_harmony(ps, hs, he)
  if LADDER_OPTS.octaves then return fill_octaves(pool) end
  return build_ladder(pool, 0)
end

-- LEARN : le rythme et le mouvement déjà écrits dans la première fenêtre de
-- la sélection, lus dans `p` (à sa longueur et sa grille) ; la hauteur de
-- chaque pas est la place de sa note dans le pool local. Au même instant,
-- c'est la note la plus aiguë qui trace le mouvement.
local function learn_pattern(ps, p, harmony)
  if not ps or not ps.qn0 then return 0 end
  local q = ps.qn0
  local we = window_end(ps, q, p.bars)
  local step_qn = PAT_GRIDS[p.grid].qn
  local steps = pattern_steps(p, ps)
  local by_step = {}
  for _, n in ipairs(ps.notes) do
    if n.qn_s >= q - 1e-6 and n.qn_s < we - 1e-6 then
      local st = math.floor((n.qn_s - q) / step_qn + 0.5)
      if st < steps and (not by_step[st] or n.pitch > by_step[st].pitch) then by_step[st] = n end
    end
  end
  local rhythm, motion = {}, {}
  for st = 0, steps - 1 do
    local n = by_step[st]
    if n then
      local len = math.floor((math.min(n.qn_e, we) - n.qn_s) / step_qn + 0.5)
      rhythm[#rhythm + 1] = { step = st, len = clamp(len, 1, steps - st) }
      -- La place de la note jouée dans le pool local.
      local ladder = ladder_at(ps, q, we, n.qn_s, harmony)
      local best, bi = math.huge, 1
      for i, r in ipairs(ladder) do
        if math.abs(r.pitch - n.pitch) < best then best, bi = math.abs(r.pitch - n.pitch), i end
      end
      motion[#motion + 1] = { t = st / steps, v = #ladder > 1 and (bi - 1) / (#ladder - 1) or 0 }
    end
  end
  if #rhythm == 0 then return 0 end
  if motion[1].t > 0 then table.insert(motion, 1, { t = 0, v = motion[1].v }) end
  if motion[#motion].t < 1 then motion[#motion + 1] = { t = 1, v = motion[#motion].v } end
  -- Apprise sur tout le pattern : un seul cycle.
  p.rhythm, p.motion, p.cycles = rhythm, motion, 1
  -- La courbe apprise est déjà la vraie : les limites repartent à zéro.
  p.limits = pat_default_limits(p.limits and p.limits.op)
  return #rhythm
end

-- POLISH : casser les répétitions (designer, 2026-11-16). Une courbe lente
-- sur un petit pool donne des paliers (D D D D D D) ; on limite le nombre
-- d'attaques de la même note de suite, sans sortir du pool.
local PAT_REPEATS = {
  { key = 'keep', label = 'Keep',
    tip = 'Repeated notes are played as the curve gives them.' },
  { key = 'neighbor', label = 'Neighbour',
    tip = 'After the maximum, the next attack moves to the neighbouring note of the pool, in the direction of the curve (above on a flat part): D D E D D E.' },
  { key = 'alternate', label = 'Above / below',
    tip = 'After the maximum, the next attack moves to the note above, then the time after to the note below, like an ornament: D D E D D C.' },
  { key = 'hold', label = 'Hold',
    tip = 'After the maximum, the note is held instead of played again: D D———. A rest in the rhythm ends the hold; after a rest, the neighbouring note is used.' },
}

-- Les attaques d'une fenêtre : pour chaque note du rythme, son début, sa
-- fin, son échelle locale et son barreau (idx), et le sens de la courbe.
local function plan_window(ps, p, q, we, harmony, last_ladder)
  local step_qn = PAT_GRIDS[p.grid].qn
  local steps = pattern_steps(p, ps)
  local hits, busy = {}, {}
  for _, r in ipairs(p.rhythm) do
    if r.step < steps then
      for st = r.step, math.min(r.step + r.len, steps) - 1 do busy[st] = true end
      local s = q + r.step * step_qn
      -- Le pool local du pas ; un pas sans note autour reprend le précédent.
      local ladder = ladder_at(ps, q, we, s, harmony)
      if #ladder > 0 then last_ladder = ladder else ladder = last_ladder end
      if ladder and #ladder > 0 then
        local t, dt = r.step / steps, 1 / steps
        -- La courbe est UN cycle, répété ×cycles sur le pattern ; les
        -- limites, elles, courent sur tout le pattern.
        local cyc = math.max(1, p.cycles or 1)
        local function at(x)
          local u = x * cyc
          local k = math.floor(u)
          u = k >= cyc and 1 or u - k
          return limit_v(p.limits, x, clamp(poly_at(p.motion, u), 0, 1))
        end
        local v = at(t)
        hits[#hits + 1] = {
          s = s, e = math.min(s + r.len * step_qn, we, ps.qn_end), step = r.step,
          ladder = ladder, idx = math.floor(v * (#ladder - 1) + 0.5) + 1,
          slope = at(math.min(1, t + dt)) - at(math.max(0, t - dt)),
        }
      end
    end
  end
  table.sort(hits, function(a, b) return a.s < b.s end)
  return hits, busy, steps, step_qn, last_ladder
end

-- Pas plus de `max` attaques de la même hauteur de suite (modifie `hits`
-- en place ; retourne la liste jouée -- 'hold' en retire les attaques
-- tenues).
local function polish_hits(hits, mode, max)
  if mode == 'keep' or #hits < 2 then return hits end
  max = math.max(1, math.floor(max or 2))
  local function pitch_of(h) return h.ladder[h.idx].pitch end
  local out, run, flip = {}, 0, false
  for i, h in ipairs(hits) do
    local prev = out[#out]
    local pitch = pitch_of(h)
    run = (prev and pitch_of(prev) == pitch) and run + 1 or 1
    if run <= max then
      out[#out + 1] = h
    elseif mode == 'hold' and prev.e >= h.s - 1e-6 then
      prev.e = math.max(prev.e, h.e)   -- tenue : pas de nouvelle attaque
    else
      -- La voisine : dans le sens voulu d'abord, sinon de l'autre côté ;
      -- en évitant la note qui suit (pour ne pas créer une autre répétition).
      local dir
      if mode == 'alternate' then
        flip = not flip
        dir = flip and 1 or -1
      else
        dir = h.slope < -1e-6 and -1 or 1
      end
      local nxt = hits[i + 1] and pitch_of(hits[i + 1])
      local n, pick, fallback = #h.ladder, nil, nil
      for _, c in ipairs({ h.idx + dir, h.idx - dir }) do
        if c >= 1 and c <= n then
          fallback = fallback or c
          if not pick and h.ladder[c].pitch ~= nxt then pick = c end
        end
      end
      pick = pick or fallback
      if pick then h.idx, run = pick, 1 end
      out[#out + 1] = h
    end
  end
  return out
end

local stack_for   -- définie plus bas (Restack)

-- Les notes produites, et le buffer complet. Sans rythme à jouer : la
-- capture telle quelle. `rep` : { mode, max } du Polish, et restack,
-- restack_local, unit.
local function render_pat(ps, pats, sequence, leftover, harmony, rep)
  ps.out_count = 0
  if not ps.qn0 then return ps.buf end
  local seq = parse_sequence(sequence, pats)
  local any = false
  for _, i in ipairs(seq) do if #pats[i].rhythm > 0 then any = true end end
  if not any then return ps.buf end

  local made, dedup = {}, {}
  local function make(s, e, chan, pitch, vel)
    if s >= ps.qn_end - 1e-9 or e <= s + 1e-9 then return end
    local ppq_s = math.floor(reaper.MIDI_GetPPQPosFromProjQN(ps.take, s) + 0.5)
    local key = ppq_s * 4096 + chan * 128 + pitch
    if dedup[key] then return end
    dedup[key] = true
    made[#made + 1] = { ppq_s = ppq_s, ppq_e = reaper.MIDI_GetPPQPosFromProjQN(ps.take, e),
                        chan = chan, pitch = clamp(pitch, 0, 127), vel = vel }
  end

  -- 1. Les attaques de toutes les fenêtres ; 2. le Polish sur toute la
  -- suite (une répétition peut chevaucher deux fenêtres) ; 3. les notes ;
  -- 4. les restes de chaque fenêtre.
  local q, k, last_ladder = ps.qn0, 0, nil
  local wins, all = {}, {}
  local guard = 0
  while q < ps.qn_end - 1e-9 and guard < 10000 do
    guard = guard + 1
    local p = pats[seq[(k % #seq) + 1]]
    local we = window_end(ps, q, p.bars)
    local hits, busy, steps, step_qn
    hits, busy, steps, step_qn, last_ladder = plan_window(ps, p, q, we, harmony, last_ladder)
    local w = { q = q, we = we, busy = busy, steps = steps, step_qn = step_qn, played = {} }
    wins[#wins + 1] = w
    for _, h in ipairs(hits) do h.win = w; all[#all + 1] = h end
    q, k = we, k + 1
  end

  all = polish_hits(all, rep and rep.mode or 'keep', rep and rep.max or 2)
  for _, h in ipairs(all) do
    local hit = h.ladder[h.idx]
    make(h.s, h.e, hit.src.chan, hit.pitch, hit.src.vel)
    h.win.played[hit.pitch] = true
    -- Restack : les voisines de l'empilement d'origine, avec elle.
    local stack = stack_for(ps, h, rep)
    if stack then
      for _, n in ipairs(stack) do
        if n.pitch ~= hit.pitch then
          make(h.s, h.e, n.chan, n.pitch, n.vel)
          h.win.played[n.pitch] = true
        end
      end
    end
  end

  for _, w in ipairs(wins) do
    local q, we, steps, step_qn, busy, played = w.q, w.we, w.steps, w.step_qn, w.busy, w.played
    -- Les notes qui commencent dans la fenêtre et que le pattern ne joue pas.
    if leftover ~= 'remove' then
      local rest = {}
      for _, n in ipairs(ps.notes) do
        if n.qn_s >= q - 1e-6 and n.qn_s < we - 1e-6 and not played[n.pitch] then rest[#rest + 1] = n end
      end
      table.sort(rest, function(a, b)
        if math.abs(a.qn_s - b.qn_s) > 1e-6 then return a.qn_s < b.qn_s end
        return a.pitch < b.pitch
      end)
      local i = 1
      if leftover == 'interleave' then
        for st = 0, steps - 1 do
          if i > #rest then break end
          if not busy[st] then
            local n, s = rest[i], q + st * step_qn
            make(s, math.min(s + step_qn, we, ps.qn_end), n.chan, n.pitch, n.vel)
            i = i + 1
          end
        end
      end
      for j = i, #rest do   -- en place (Keep, et ce qui n'a pas trouvé de pas libre)
        local n = rest[j]
        make(n.qn_s, n.qn_e, n.chan, n.pitch, n.vel)
      end
    end
  end
  ps.out_count = #made

  -- Le reste de la take, et les nouvelles notes (sélectionnées) ; triés par
  -- position, les note-off avant les note-on au même instant.
  local list, order = {}, 0
  local function add(ppq, flags, msg, rank)
    order = order + 1
    list[#list + 1] = { ppq = math.floor(ppq + 0.5), flags = flags, msg = msg, rank = rank, order = order }
  end
  for i, e in ipairs(ps.events) do
    if not ps.drop[i] then
      local kind = (e.msg:byte(1) or 0) & 0xF0
      local off = kind == 0x80 or (kind == 0x90 and (e.msg:byte(3) or 0) == 0)
      add(e.ppq, e.flags, e.msg, off and 0 or 1)
    end
  end
  for _, n in ipairs(made) do
    add(n.ppq_s, 1, string.char(0x90 | n.chan, n.pitch, n.vel), 1)
    add(n.ppq_e, 1, string.char(0x80 | n.chan, n.pitch, 0), 0)
  end
  table.sort(list, function(a, b)
    if a.ppq ~= b.ppq then return a.ppq < b.ppq end
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.order < b.order
  end)
  return build_buffer(list, function(_, e) return e.msg end, function(_, e) return e.flags end)
end

-- RESTACK (designer, 2026-11-16) : une note jouée par le pattern qui
-- faisait partie d'un empilement d'origine peut ramener ses voisines.
--  * l'empilement doit tenir dans le pool de la note (même accord) ; le
--    plus proche dans le temps ;
--  * `restack_local` : seulement si la note tombe dans la même mesure /
--    le même temps / la même croche que l'empilement d'origine.
local RESTACK_UNITS = {
  { key = 'bar', label = 'Same bar', tip = 'Only in the bar where the chord was.' },
  { key = 'beat', label = 'Same beat', tip = 'Only on the beat where the chord was.' },
  { key = 'eighth', label = 'Same 8th', tip = 'Only on the eighth note where the chord was.' },
}

-- La case de temps d'une position : la mesure, ou mesure + temps / croche.
local function slot_key(qn, unit)
  local mi, ms = reaper.TimeMap_QNToMeasures(0, qn)
  mi, ms = mi or 0, ms or 0
  if unit == 'bar' then return mi end
  local u = 0.5
  if unit == 'beat' then
    local _, denom = reaper.TimeMap_GetTimeSigAtTime(0, reaper.TimeMap2_QNToTime(0, qn))
    u = (tonumber(denom) and denom > 0) and 4 / denom or 1
  end
  return mi * 4096 + math.floor((qn - ms) / u + 1e-6)
end

-- Les notes de l'empilement à rejouer avec `h`, ou nil (déclarée avant
-- render_pat).
function stack_for(ps, h, opt)
  if not (opt and opt.restack) or not ps.groups or #ps.groups == 0 then return nil end
  local pitch = h.ladder[h.idx].pitch
  local in_pool = {}
  for _, r in ipairs(h.ladder) do in_pool[r.pitch] = true end
  local unit = opt.unit or 'beat'
  local hk = opt.restack_local and slot_key(h.s + 1e-4, unit) or nil
  local best, bd = nil, nil
  for _, g in ipairs(ps.groups) do
    local has, fits = false, true
    for _, n in ipairs(g.notes) do
      if n.pitch == pitch then has = true end
      if not in_pool[n.pitch] then fits = false end
    end
    if has and fits then
      local ok = true
      if hk then
        -- Un accord joué un poil avant le temps compte sur ce temps.
        g.keys[unit] = g.keys[unit] or slot_key(g.qn + 0.03, unit)
        ok = g.keys[unit] == hk
      end
      local d = math.abs(g.qn - h.s)
      if ok and (not bd or d < bd) then best, bd = g, d end
    end
  end
  return best and best.notes or nil
end

-- Le Polish, groupé dans une table (limite des 200 locals du chunk).
local PAT_POLISH = { modes = PAT_REPEATS, plan = plan_window, apply = polish_hits,
                     default_limits = pat_default_limits, limit_v = limit_v,
                     stack = stack_for, units = RESTACK_UNITS,
                     grid_for_qn = grid_for_qn, std_grids = STD_GRIDS,
                     ladder_opts = LADDER_OPTS }

return PAT_GRIDS, PAT_LEFTOVER, PAT_HARMONY, new_pattern, patterns_to_text, patterns_from_text,
       pattern_steps, capture_pat, window_end, window_harmony, ladder_at, learn_pattern,
       render_pat, note_name, PAT_POLISH
end)()

local function ext_num(key, default) return tonumber(reaper.GetExtState(EXT_SECTION, key)) or default end

local ui = {
  tab = ({ env = 'env', vel = 'vel', pat = 'pat' })[reaper.GetExtState(EXT_SECTION, 'tab')] or 'env',
  auto_channel = HAS_SWS and reaper.GetExtState(EXT_SECTION, 'auto_channel') == '1',
  env_mode = reaper.GetExtState(EXT_SECTION, 'env_mode') == 'range' and 'range' or 'shape',
}

-- Envelopes. Smooth et Thin repartent de zéro à chaque capture : les faders
-- disent toujours ce qui est appliqué. Les autres sont des préférences.
local params = {
  smooth = 0.0, thin = 0.0,
  amount = ext_num('amount', 1.0),
  keep_edges = reaper.GetExtState(EXT_SECTION, 'keep_edges') ~= '0',
  trend = ext_num('trend', 0.12),
  -- Range : 'scale' remappe la plage entre les limites, 'clamp' écrête.
  range_op = reaper.GetExtState(EXT_SECTION, 'range_op') == 'clamp' and 'clamp' or 'scale',
  -- Le pattern rythmique (préférences ; l'Amount est par lane, plus bas).
  epat = VPAT.from_text(reaper.GetExtState(EXT_SECTION, 'env_pat')),
  ep_mode = reaper.GetExtState(EXT_SECTION, 'env_pat_mode') == 'set' and 'set' or 'mul',
  ep_low = clamp(ext_num('env_pat_low', 0.0), 0, 1),
  ep_high = clamp(ext_num('env_pat_high', 1.0), 0, 1),
  ep_glide = clamp(ext_num('env_pat_glide', 0.0), 0, 1),
  ep_edges = reaper.GetExtState(EXT_SECTION, 'env_pat_edges') ~= '0',   -- des points aux bords des pas
  -- Du hasard : Vary (chaque occurrence d'un pas), Jitter (chaque point).
  ep_vary = clamp(ext_num('env_pat_vary', 0.0), 0, 1),
  ep_jitter = clamp(ext_num('env_pat_jitter', 0.0), 0, 1),
  ep_seed = ext_num('env_pat_seed', 1),
  -- La résolution (index de ENV_RES, 1 = Off) : repart à Off à chaque
  -- capture, comme Thin ; Only grid est une préférence.
  res = 1,
  res_only = reaper.GetExtState(EXT_SECTION, 'env_res_only') == '1',
  res_gaps = reaper.GetExtState(EXT_SECTION, 'env_res_gaps') ~= '0',   -- combler les trous
}

-- Velocity. Les faders repartent à leur neutre à chaque capture ; le style,
-- la plage et le seed sont des préférences.
local VP_NEUTRAL = { offset = 0.5, range = 0.5, pattern = 0.0, variation = 0.0 }
local vparams = {
  offset = 0.5, range = 0.5, pattern = 0.0, variation = 0.0,
  style = clamp(math.floor(ext_num('vel_style', 1)), 1, #STYLES),
  low = clamp(math.floor(ext_num('vel_low', 64)), 1, 127),
  high = clamp(math.floor(ext_num('vel_high', 112)), 1, 127),
  seed = ext_num('vel_seed', 1),
  vpat = VPAT.from_text(reaper.GetExtState(EXT_SECTION, 'vel_pat')),   -- le pattern Custom
}

local take_cur, last_buf = nil, nil
local snap, env_stale = nil, false      -- capture Envelopes
local vsnap, vel_stale = nil, false     -- capture Velocity
local psnap, pat_stale = nil, false     -- capture Pattern
-- Les patterns sont le contenu de l'utilisateur : gardés d'une session à
-- l'autre, jamais remis à zéro par une capture.
local pat = {
  -- 'patterns3' : un pattern est un rythme et un mouvement depuis la v3.2 ;
  -- ceux des versions précédentes (des degrés) ne sont pas relus.
  patterns = patterns_from_text(reaper.GetExtState(EXT_SECTION, 'patterns3')),
  current = 1,
  sequence = reaper.GetExtState(EXT_SECTION, 'pat_sequence'),
  leftover = reaper.GetExtState(EXT_SECTION, 'pat_leftover'),
  -- La portée du pool local (index de PAT_HARMONY) : chaque mesure par défaut.
  harmony = clamp(math.floor(tonumber(reaper.GetExtState(EXT_SECTION, 'pat_harmony')) or 1), 1, #PAT_HARMONY),
  applied = false,   -- la sélection capturée a-t-elle reçu le pattern ?
  -- Polish : pas plus de rep_max attaques de la même note de suite.
  rep_mode = reaper.GetExtState(EXT_SECTION, 'pat_rep_mode'),
  rep_max = clamp(math.floor(tonumber(reaper.GetExtState(EXT_SECTION, 'pat_rep_max')) or 2), 1, 8),
  -- Restack : rejouer les empilements d'origine ; seulement à leur place ?
  restack = reaper.GetExtState(EXT_SECTION, 'pat_restack') == '1',
  restack_local = reaper.GetExtState(EXT_SECTION, 'pat_restack_local') == '1',
  restack_unit = reaper.GetExtState(EXT_SECTION, 'pat_restack_unit'),
  -- Snap : la courbe et les limites aimantées au grid (pas, lignes du pool).
  snap = reaper.GetExtState(EXT_SECTION, 'pat_snap') == '1',
  -- Fill octaves : les trous du pool comblés par ses notes à d'autres octaves.
  fill_oct = reaper.GetExtState(EXT_SECTION, 'pat_fill_oct') == '1',
}
PAT_POLISH.ladder_opts.octaves = pat.fill_oct
do
  local ok = false
  for _, o in ipairs(PAT_LEFTOVER) do if o.key == pat.leftover then ok = true end end
  if not ok then pat.leftover = 'keep' end
  ok = false
  for _, o in ipairs(PAT_POLISH.modes) do if o.key == pat.rep_mode then ok = true end end
  if not ok then pat.rep_mode = 'keep' end
  ok = false
  for _, o in ipairs(PAT_POLISH.units) do if o.key == pat.restack_unit then ok = true end end
  if not ok then pat.restack_unit = 'beat' end
end

-- Les options de rendu du Pattern (Polish, Restack), pour le rendu et l'aperçu.
local function pat_options()
  return { mode = pat.rep_mode, max = pat.rep_max, restack = pat.restack,
           restack_local = pat.restack_local, unit = pat.restack_unit }
end
local shapes = {}                       -- [lane] = nœuds de la forme
local ranges = {}                       -- [lane] = limites (plancher, plafond)
-- [lane] = Amount du pattern rythmique : comme les faders, il repart de
-- zéro à chaque capture (il dit toujours ce qui est appliqué).
local ep_amount = {}

-- LES PAS DANS LE TEMPS : le début de chaque pas du pattern, de la mesure
-- du premier point au dernier -- { qn, t, ppq, k (0..N-1) }. Mêmes places
-- que VPAT.pos : N pas par cycle, en temps de la signature de chaque
-- mesure, les cycles de plusieurs mesures partant de la première. Gardé
-- dans la capture tant que le cycle et le nombre de pas ne changent pas.
local function env_step_grid()
  if not snap or not snap.qs0 then return {} end
  local v = params.epat
  local N = #v.levels
  local cy = VPAT.CYCLES[v.cycle] or VPAT.CYCLES[2]
  local key = v.cycle .. ':' .. N
  if snap.sgrid_key == key then return snap.sgrid end
  local steps = {}
  if N > 0 then
    local qn_end = reaper.TimeMap2_timeToQN(0, snap.t_end)
    local q, rb, guard = snap.qs0, 0, 0
    while q <= qn_end + 1e-9 and guard < 4000 do
      guard = guard + 1
      local num, denom = reaper.TimeMap_GetTimeSigAtTime(0, reaper.TimeMap2_QNToTime(0, q) + 1e-6)
      local _, ms, me = reaper.TimeMap_QNToMeasures(0, q + 1e-6)
      -- occ : la n-ième occurrence de pas depuis le début (comme
      -- VPAT.cycle_index), pour Vary.
      local function add(u, k, cyc)
        local qn = ms + u * 4 / denom
        if qn < me - 1e-9 and #steps < 20000 then steps[#steps + 1] = { qn = qn, k = k, occ = cyc * N + k } end
      end
      if cy.beats then
        local per_bar = math.ceil(num / cy.beats)
        for b = 0, num - 1, cy.beats do
          for k = 0, N - 1 do add(b + k / N * cy.beats, k, rb * per_bar + b // cy.beats) end
        end
      else
        local c = rb % cy.bars
        for k = 0, N - 1 do
          local u = k / N * cy.bars * num - c * num
          if u >= -1e-9 and u < num - 1e-9 then add(math.max(u, 0), k, rb // cy.bars) end
        end
      end
      if me <= q + 1e-9 then break end
      q, rb = me, rb + 1
    end
    for _, st in ipairs(steps) do
      st.t = reaper.TimeMap2_QNToTime(0, st.qn)
      st.ppq = math.floor(reaper.MIDI_GetPPQPosFromProjQN(snap.take, st.qn) + 0.5)
    end
  end
  snap.sgrid, snap.sgrid_key = steps, key
  return steps
end

-- Les points à ajouter aux bords des pas, triés : où le niveau change, une
-- marche franche (un point un tick avant le bord, au niveau du pas qui
-- finit, et un sur le bord) ; avec Glide, le glissé (début, trois points
-- dedans, le bord). Rien là où deux pas voisins ont le même niveau.
local GLIDE_FRACTIONS = { 0, 0.25, 0.5, 0.75 }
local function env_edges(v, glide, vary)
  local grid = env_step_grid()
  local out = {}
  for j = 2, #grid do
    local p, s = grid[j - 1], grid[j]
    local a, b = v.levels[p.k + 1] or 0, v.levels[s.k + 1] or 0
    if vary then a, b = vary(p.occ, a), vary(s.occ, b) end
    if math.abs(a - b) > 1e-4 then
      if glide <= 1e-3 then
        out[#out + 1] = { ppq = s.ppq - 1, t = s.t - 1e-4, w = a }
      else
        for _, f in ipairs(GLIDE_FRACTIONS) do
          local qn = s.qn - glide * (s.qn - p.qn) * (1 - f)
          out[#out + 1] = { ppq = math.floor(reaper.MIDI_GetPPQPosFromProjQN(snap.take, qn) + 0.5),
                            t = reaper.TimeMap2_QNToTime(0, qn),
                            w = a + (b - a) * (1 - math.cos(math.pi * f)) * 0.5 }
        end
      end
      out[#out + 1] = { ppq = s.ppq, t = s.t, w = b }
    end
  end
  return out
end

-- Les résolutions : un pas de grille en noires (QN).
local ENV_RES = {
  { label = 'Off' },
  { label = '1/4', qn = 1 }, { label = '1/8', qn = 0.5 }, { label = '1/16', qn = 0.25 },
  { label = '1/32', qn = 0.125 }, { label = '1/64', qn = 0.0625 }, { label = '1/128', qn = 0.03125 },
  { label = '1/8 T', qn = 1 / 3 }, { label = '1/16 T', qn = 1 / 6 }, { label = '1/32 T', qn = 1 / 12 },
}

-- Les points de la grille de résolution sur toute la capture, avec leur
-- place dans la mesure (pour le pattern) ; gardés dans la capture.
local function env_res_grid(qn_step)
  if not snap or not snap.t_start then return {} end
  if snap.rgrid_key == qn_step then return snap.rgrid end
  local pts = {}
  local q0 = reaper.TimeMap2_timeToQN(0, snap.t_start)
  local q1 = reaper.TimeMap2_timeToQN(0, snap.t_end)
  local i = math.floor(q0 / qn_step + 1e-9)
  while i * qn_step <= q1 + 1e-9 and #pts < 60000 do
    local qn = i * qn_step
    if qn >= q0 - 1e-9 then
      local t = reaper.TimeMap2_QNToTime(0, qn)
      local num, denom = reaper.TimeMap_GetTimeSigAtTime(0, t + 1e-6)
      local bar, qs = reaper.TimeMap_QNToMeasures(0, qn + 1e-9)
      pts[#pts + 1] = { ppq = math.floor(reaper.MIDI_GetPPQPosFromProjQN(snap.take, qn) + 0.5), t = t,
                        u = math.max(0, (qn - qs) * denom / 4), bar = bar - (snap.bar0 or 0),
                        num = num, denom = denom }
    end
    i = i + 1
  end
  snap.rgrid, snap.rgrid_key = pts, qn_step
  return pts
end

-- Les éléments d'une liste triée par ppq, strictement entre p0 et p1.
local function ppq_slice(all, p0, p1)
  local lo, hi = 1, #all + 1
  while lo < hi do
    local mid = (lo + hi) // 2
    if all[mid].ppq <= p0 then lo = mid + 1 else hi = mid end
  end
  local res = {}
  for i = lo, #all do
    if all[i].ppq >= p1 then break end
    res[#res + 1] = all[i]
  end
  return res
end

-- Ce que render_env reçoit du pattern rythmique (et de la résolution).
local function env_pattern()
  local v, glide = params.epat, params.ep_glide
  local seed, va, ji = params.ep_seed, params.ep_vary * 0.5, params.ep_jitter * 0.25
  local vary = va > 0 and function(occ, l) return clamp(l + rnd(seed, occ) * va, 0, 1) end or nil
  local ep = { amount = ep_amount, low = params.ep_low, high = params.ep_high, mode = params.ep_mode,
               at = function(e) return VPAT.level_at(v, e, glide, vary) end,
               -- Jitter : un écart par point, stable (sa place / son tick).
               jitter = ji > 0 and function(key) return rnd(seed + 101, key) * ji end or nil }
  if params.ep_edges then
    local all = nil   -- calculés une fois par rendu, au premier segment qui en veut
    ep.edges = function(p0, p1)
      all = all or env_edges(v, glide, vary)
      return ppq_slice(all, p0, p1)
    end
  end
  ep.gaps = params.res_gaps   -- les trous : la grille et les bords des pas
  local R = ENV_RES[params.res]
  if R and R.qn then
    ep.res_only = params.res_only
    ep.res = function(p0, p1) return ppq_slice(env_res_grid(R.qn), p0, p1) end
  end
  return ep
end
local vnodes = {}                       -- nœuds de la forme des vélocités
local current_lane = nil

local function active_take()
  local editor = reaper.MIDIEditor_GetActive()
  if not editor then return nil end
  local take = reaper.MIDIEditor_GetTake(editor)
  if take and reaper.ValidatePtr(take, 'MediaItem_Take*') then return take end
  return nil
end

local function env_recapture(take, buf)
  snap, env_stale = capture_env(take, buf), false
  params.smooth, params.thin, params.res = 0.0, 0.0, 1
  shapes, ranges, ep_amount = {}, {}, {}
  for _, L in ipairs(snap.lanes) do
    shapes[L.key] = { { t = L.t0, d = 0 }, { t = L.t1, d = 0 } }
    ranges[L.key] = default_limits(L)
  end
  if not (current_lane and snap.lane_by_key[current_lane]) then
    current_lane = snap.lanes[1] and snap.lanes[1].key or nil
  end
  render_env(snap, params, shapes, ranges, env_pattern())
end

local function vel_recapture(take, buf)
  vsnap, vel_stale = capture_vel(take, buf), false
  for k, v in pairs(VP_NEUTRAL) do vparams[k] = v end
  vnodes = {}
  if vsnap.t0 then vnodes = { { t = vsnap.t0, d = 0 }, { t = vsnap.t1, d = 0 } } end
  render_vel(vsnap, vparams, vnodes)
end

local function pat_recapture(take, buf)
  psnap, pat_stale = capture_pat(take, buf), false
  pat.applied = false
  psnap.out_count = 0
end

-- Recapture tout dès que la take change ou bouge hors de nous. Après une
-- écriture d'un onglet, les autres sont recapturés quand on y revient.
local function sync()
  local take = active_take()
  if not take then
    take_cur, last_buf, snap, vsnap, psnap = nil, nil, nil, nil, nil
    return
  end
  local ok, cur = reaper.MIDI_GetAllEvts(take, '')
  if not ok then return end
  if take ~= take_cur or cur ~= last_buf then
    take_cur, last_buf = take, cur
    env_recapture(take, cur)
    vel_recapture(take, cur)
    pat_recapture(take, cur)
  elseif ui.tab == 'env' and env_stale then
    env_recapture(take, cur)
  elseif ui.tab == 'vel' and vel_stale then
    vel_recapture(take, cur)
  elseif ui.tab == 'pat' and pat_stale then
    pat_recapture(take, cur)
  end
end

local function write(take, buf)
  reaper.MIDI_SetAllEvts(take, buf)
  local _, cur = reaper.MIDI_GetAllEvts(take, '')
  last_buf = cur
end

local function env_apply()
  if not snap or snap.count == 0 then return end
  write(snap.take, render_env(snap, params, shapes, ranges, env_pattern()))
  vel_stale, pat_stale = true, true
end

local function vel_apply()
  if not vsnap or #vsnap.notes == 0 then return end
  write(vsnap.take, render_vel(vsnap, vparams, vnodes))
  env_stale, pat_stale = true, true
end

-- Le pattern sur la sélection capturée ; `restore` : la capture telle quelle.
local function pat_apply(restore)
  if not psnap or #psnap.notes == 0 then return end
  local buf
  if restore then
    buf, psnap.out_count, pat.applied = psnap.buf, 0, false
  else
    buf, pat.applied = render_pat(psnap, pat.patterns, pat.sequence, pat.leftover, pat.harmony,
                                  pat_options()), true
  end
  write(psnap.take, buf)
  env_stale, vel_stale = true, true
end

-- COMMIT : ce que la take contient maintenant devient l'état de départ de
-- l'onglet -- ses réglages reviennent au neutre, et les éditions suivantes
-- (un Clip après un Rescale...) s'appliquent par-dessus. Rien n'est écrit :
-- le résultat l'est déjà, avec son point d'undo.
local function commit(which)
  if not last_buf then return end
  if which == 'env' and snap then
    env_recapture(snap.take, last_buf)
  elseif which == 'vel' and vsnap then
    vel_recapture(vsnap.take, last_buf)
  elseif which == 'pat' and psnap then
    pat_recapture(psnap.take, last_buf)
  end
end

local function commit_undo(take, what)
  if not take then return end
  reaper.Undo_OnStateChange_Item(0, what, reaper.GetMediaItemTake_Item(take))
end

local function save_state()
  local function put(k, v) reaper.SetExtState(EXT_SECTION, k, tostring(v), true) end
  put('tab', ui.tab)
  put('env_mode', ui.env_mode)
  put('auto_channel', ui.auto_channel and '1' or '0')
  put('amount', params.amount)
  put('keep_edges', params.keep_edges and '1' or '0')
  put('trend', params.trend)
  put('range_op', params.range_op)
  put('env_pat', VPAT.to_text(params.epat))
  put('env_pat_mode', params.ep_mode)
  put('env_pat_low', params.ep_low)
  put('env_pat_high', params.ep_high)
  put('env_pat_glide', params.ep_glide)
  put('env_pat_edges', params.ep_edges and '1' or '0')
  put('env_pat_vary', params.ep_vary)
  put('env_pat_jitter', params.ep_jitter)
  put('env_pat_seed', params.ep_seed)
  put('env_res_only', params.res_only and '1' or '0')
  put('env_res_gaps', params.res_gaps and '1' or '0')
  put('vel_style', vparams.style)
  put('vel_low', vparams.low)
  put('vel_high', vparams.high)
  put('vel_seed', vparams.seed)
  put('vel_pat', VPAT.to_text(vparams.vpat))
  put('patterns3', patterns_to_text(pat.patterns))
  put('pat_sequence', pat.sequence or '')
  put('pat_leftover', pat.leftover)
  put('pat_harmony', pat.harmony)
  put('pat_rep_mode', pat.rep_mode)
  put('pat_rep_max', pat.rep_max)
  put('pat_restack', pat.restack and '1' or '0')
  put('pat_restack_local', pat.restack_local and '1' or '0')
  put('pat_restack_unit', pat.restack_unit)
  put('pat_snap', pat.snap and '1' or '0')
  put('pat_fill_oct', pat.fill_oct and '1' or '0')
end

-- L'état on/off de l'action, pour un bouton de toolbar.
local _, _, ACTION_SECTION, ACTION_ID = reaper.get_action_context()
reaper.SetToggleCommandState(ACTION_SECTION, ACTION_ID, 1)
reaper.RefreshToolbar2(ACTION_SECTION, ACTION_ID)
reaper.atexit(function()
  save_state()
  reaper.SetToggleCommandState(ACTION_SECTION, ACTION_ID, 0)
  reaper.RefreshToolbar2(ACTION_SECTION, ACTION_ID)
end)

----------------------------------------------------------------------------
-- Interface : briques
----------------------------------------------------------------------------

local ctx = ImGui.CreateContext(SCRIPT_NAME)
local font = nil
if sym('CreateFont') and sym('Attach') and sym('PushFont') then
  local ok, f = pcall(ImGui.CreateFont, 'Segoe UI', 0)
  if ok and f then ImGui.Attach(ctx, f); font = f end
end

local FADER_W, COL_GAP, PANEL_GAP = 58, 18, 24
local PAD_X, PAD_Y = 12, 10
local NODE_R, NODE_HIT = 4.5, 8

local function pct(p) return string.format('%d %%', math.floor(p * 100 + 0.5)) end

local ENV_FADERS = {
  { key = 'smooth', label = 'Smooth', default = 0.0,
    tip = 'Smoothing radius: how far around each point the curve is averaged.',
    fmt = function(p) return string.format('%d ms', math.floor(MAX_SMOOTH_MS * p * p + 0.5)) end },
  { key = 'amount', label = 'Amount', default = 1.0, fmt = pct,
    tip = 'How much of the smoothing is applied: 0 % keeps the original, 100 % the fully smoothed curve.' },
  { key = 'thin',   label = 'Thin',   default = 0.0, fmt = pct,
    tip = 'Removes the points that are not needed to draw the curve (they are joined by straight lines).' },
}

local VEL_FADERS = {
  { key = 'offset', label = 'Offset', default = 0.5, bipolar = true,
    tip = 'Adds to or removes from every velocity.',
    fmt = function(p)
      local n = math.floor((p - 0.5) * 2 * MAX_OFFSET + 0.5)
      return (n > 0 and '+' or '') .. n
    end },
  { key = 'range', label = 'Spread', default = 0.5, bipolar = true,
    tip = 'Brings the velocities closer to their average (below 100 %) or pushes them apart (above 100 %).',
    fmt = function(p) return string.format('%d %%', math.floor(p * 200 + 0.5)) end },
}

local function faders_width(list) return FADER_W * #list + COL_GAP * (#list - 1) end

local function centered_text(ctx, x, w, colour, s)
  local tw = ImGui.CalcTextSize(ctx, s)
  ImGui.SetCursorPosX(ctx, x + (w - tw) * 0.5)
  text_coloured(ctx, colour, s)
end

-- Un fader vertical : label, slider (rempli jusqu'à la valeur, depuis le
-- milieu s'il est bipolaire), valeur. Double-clic : défaut.
local function fader(ctx, f, values, enabled, h)
  local x = ImGui.GetCursorPosX(ctx)
  ImGui.BeginGroup(ctx)
  centered_text(ctx, x, FADER_W, enabled and P.muted or P.faint, f.label)
  ImGui.SetCursorPosX(ctx, x)

  local changed, v = ImGui.VSliderDouble(ctx, '##' .. f.key, FADER_W, h, values[f.key], 0.0, 1.0, '')
  local released = ImGui.IsItemDeactivatedAfterEdit(ctx)
  tip(ctx, f.tip and (f.tip .. '\nDouble-click: default.'))
  if ImGui.IsItemHovered(ctx) and ImGui.IsMouseDoubleClicked(ctx, 0) then
    v, changed, released = f.default, true, true
  end
  if changed then values[f.key] = v end

  local x1, y1 = ImGui.GetItemRectMin(ctx)
  local x2, y2 = ImGui.GetItemRectMax(ctx)
  local function y_of(p) return y2 - (y2 - y1) * p end
  local dl = ImGui.GetWindowDrawList(ctx)
  local from = f.bipolar and 0.5 or 0
  local a, b = y_of(math.max(from, values[f.key])), y_of(math.min(from, values[f.key]))
  if b - a > 1 then ImGui.DrawList_AddRectFilled(dl, x1, a, x2, b, P.accent_soft, 7.0) end
  if f.bipolar then
    local ym = y_of(0.5)
    ImGui.DrawList_AddLine(dl, x1 + 6, ym, x2 - 6, ym, P.stroke_strong, 1.0)
  end

  centered_text(ctx, x, FADER_W, enabled and P.text or P.faint, f.fmt(values[f.key]))
  ImGui.EndGroup(ctx)
  return changed, released
end

-- Une rangée de faders. Retourne changed, released.
local function fader_row(ctx, list, values, enabled, h)
  local any_c, any_r = false, false
  for i, f in ipairs(list) do
    if i > 1 then ImGui.SameLine(ctx, 0, COL_GAP) end
    local c, r = fader(ctx, f, values, enabled, h)
    any_c, any_r = any_c or c, any_r or r
  end
  return any_c, any_r
end

-- La géométrie d'un graphe : temps en x, valeur en y, dans la VUE
-- verticale { lo, hi } (0..1 entier par défaut ; le zoom la resserre).
local function make_map(cx, cy, w, h, t0, t1, pad_x, view)
  pad_x = pad_x or PAD_X
  local vlo, vhi = 0, 1
  if view then vlo, vhi = view.lo, view.hi end
  local vspan = math.max(vhi - vlo, 1e-6)
  if t1 - t0 < 1e-6 then t1 = t0 + 1e-3 end
  local iw, ih = w - 2 * pad_x, h - 2 * PAD_Y
  return {
    t0 = t0, t1 = t1, cx = cx, cy = cy, w = w, h = h, iw = iw, ih = ih, pad_x = pad_x,
    vlo = vlo, vhi = vhi,
    tx = function(t) return cx + pad_x + (t - t0) / (t1 - t0) * iw end,
    xt = function(x) return t0 + (x - cx - pad_x) / iw * (t1 - t0) end,
    vy = function(v) return cy + h - PAD_Y - (v - vlo) / vspan * ih end,
    yv = function(y) return vlo + (cy + h - PAD_Y - y) / ih * vspan end,
  }
end

----------------------------------------------------------------------------
-- Zoom vertical : les gestes du MIDI editor de l'utilisateur
----------------------------------------------------------------------------

-- Comme le RAV (reaper_view_keys) : REAPER dit quelles actions de la
-- section MIDI Editor zooment / scrollent verticalement, et sur quels
-- raccourcis (les siens, défauts compris : CountActionShortcuts). Les
-- graphes réagissent aux mêmes gestes.
-- Une fermeture : ses aides internes ne comptent pas dans les 200 locales
-- du corps principal ; seules les sept fonctions utilisées ailleurs sortent.
local new_view, set_view, fit_view, view_input, grid_values, draw_hlines, hint_row = (function()

local MIDI_SECTION = 32060
local ZOOM_STEP    = 1.25    -- par cran de molette / appui
local MIN_SPAN     = 0.01    -- zoom maximal : 1 % de la plage
local MOD_CTRL, MOD_ALT, MOD_SHIFT, MOD_WIN = 1, 2, 4, 8

-- Un raccourci tel que REAPER l'écrit ("Ctrl+Mousewheel", "Num +",
-- "Shift+=", "Ctrl+HAUT") : { wheel = true } ou { key = ImGuiKey }, et ses
-- modificateurs. nil pour ce qu'on ne lit pas (MIDI, OSC, trackpad...).
local KEY_NAMES = {
  ['num +'] = 'Key_KeypadAdd', ['+ (pave num.)'] = 'Key_KeypadAdd', ['+ (pavé num.)'] = 'Key_KeypadAdd',
  ['numpad +'] = 'Key_KeypadAdd', ['num -'] = 'Key_KeypadSubtract', ['- (pave num.)'] = 'Key_KeypadSubtract',
  ['- (pavé num.)'] = 'Key_KeypadSubtract', ['numpad -'] = 'Key_KeypadSubtract',
  ['='] = 'Key_Equal', ['-'] = 'Key_Minus', ['+'] = 'Key_Equal',
  ['up'] = 'Key_UpArrow', ['haut'] = 'Key_UpArrow', ['down'] = 'Key_DownArrow', ['bas'] = 'Key_DownArrow',
  ['left'] = 'Key_LeftArrow', ['gauche'] = 'Key_LeftArrow', ['right'] = 'Key_RightArrow', ['droite'] = 'Key_RightArrow',
  ['pageup'] = 'Key_PageUp', ['page up'] = 'Key_PageUp', ['page précédente'] = 'Key_PageUp', ['page precedente'] = 'Key_PageUp',
  ['pagedown'] = 'Key_PageDown', ['page down'] = 'Key_PageDown', ['page suivante'] = 'Key_PageDown',
  ['home'] = 'Key_Home', ['end'] = 'Key_End', ['space'] = 'Key_Space', ['espace'] = 'Key_Space',
}

local function parse_shortcut(desc)
  local s, mods = desc, 0
  while true do
    local m, rest = s:match('^([%a]+)%+(.+)$')
    if not m then break end
    local ml = m:lower()
    if ml == 'ctrl' or ml == 'strg' or ml == 'cmd' then mods = mods | MOD_CTRL
    elseif ml == 'alt' or ml == 'opt' then mods = mods | MOD_ALT
    elseif ml == 'shift' or ml == 'maj' or ml == 'umschalt' then mods = mods | MOD_SHIFT
    elseif ml == 'win' or ml == 'super' then mods = mods | MOD_WIN
    else break end
    s = rest
  end
  local k = s:lower():gsub('^%s+', ''):gsub('%s+$', '')
  if k == 'mousewheel' then return { wheel = true, mods = mods } end
  local name = KEY_NAMES[k]
  if not name then
    if k:match('^%a$') then name = 'Key_' .. k:upper()
    elseif k:match('^%d$') then name = 'Key_' .. k
    elseif k:match('^f%d%d?$') then name = 'Key_' .. k:upper() end
  end
  local key = name and sym(name)
  if not key then return nil end
  return { key = key, mods = mods }
end

local view_keys = nil

local function build_view_keys()
  local K = { zoom_wheel = {}, scroll_wheel = {}, zoom_in = {}, zoom_out = {} }
  local sec = reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(MIDI_SECTION)
  local zoom_in_cmds, zoom_out_cmds, zoom_wheel_cmds, scroll_wheel_cmds = {}, {}, {}, {}
  if sec and reaper.kbd_enumerateActions then
    local i = 0
    while i < 20000 do
      local cmd, name = reaper.kbd_enumerateActions(sec, i)
      if not cmd or cmd == 0 then break end
      local n = (name or ''):lower()
      if n:find('^view:') then
        local rev = n:find('reverse') ~= nil
        local wheel = n:find('mousewheel') or n:find('relative')
        if n:find('zoom') and n:find('vertical') and not n:find('snap') then
          if wheel then zoom_wheel_cmds[#zoom_wheel_cmds + 1] = { cmd = cmd, reversed = rev }
          elseif n:find('zoom in') then zoom_in_cmds[#zoom_in_cmds + 1] = cmd
          elseif n:find('zoom out') then zoom_out_cmds[#zoom_out_cmds + 1] = cmd end
        elseif n:find('scroll') and n:find('vertical') and wheel and not n:find('page') then
          scroll_wheel_cmds[#scroll_wheel_cmds + 1] = { cmd = cmd, reversed = rev }
        end
      end
      i = i + 1
    end
  end
  if #zoom_in_cmds == 0 then zoom_in_cmds = { 40111 } end    -- View: Zoom in vertically
  if #zoom_out_cmds == 0 then zoom_out_cmds = { 40112 } end  -- View: Zoom out vertically

  local function shortcuts_of(cmd)
    local out = {}
    if not (sec and reaper.CountActionShortcuts and reaper.GetActionShortcutDesc) then return out end
    for j = 0, reaper.CountActionShortcuts(sec, cmd) - 1 do
      local ok, desc = reaper.GetActionShortcutDesc(sec, cmd, j)
      local g = ok and desc and parse_shortcut(desc)
      if g then out[#out + 1] = g end
    end
    return out
  end
  for _, a in ipairs(zoom_wheel_cmds) do
    for _, g in ipairs(shortcuts_of(a.cmd)) do
      if g.wheel then K.zoom_wheel[#K.zoom_wheel + 1] = { mods = g.mods, reversed = a.reversed } end
    end
  end
  for _, a in ipairs(scroll_wheel_cmds) do
    for _, g in ipairs(shortcuts_of(a.cmd)) do
      if g.wheel then K.scroll_wheel[#K.scroll_wheel + 1] = { mods = g.mods, reversed = a.reversed } end
    end
  end
  for _, cmd in ipairs(zoom_in_cmds) do
    for _, g in ipairs(shortcuts_of(cmd)) do if g.key then K.zoom_in[#K.zoom_in + 1] = g end end
  end
  for _, cmd in ipairs(zoom_out_cmds) do
    for _, g in ipairs(shortcuts_of(cmd)) do if g.key then K.zoom_out[#K.zoom_out + 1] = g end end
  end
  -- Le défaut de REAPER si rien n'a pu être lu : Ctrl + molette zoome.
  if #K.zoom_wheel == 0 then K.zoom_wheel[1] = { mods = MOD_CTRL, reversed = false } end
  return K
end

local function imgui_mods(ctx)
  local m, b = ImGui.GetKeyMods(ctx), 0
  if m & ImGui.Mod_Ctrl ~= 0 then b = b | MOD_CTRL end
  if m & ImGui.Mod_Alt ~= 0 then b = b | MOD_ALT end
  if m & ImGui.Mod_Shift ~= 0 then b = b | MOD_SHIFT end
  local super = sym('Mod_Super')
  if super and m & super ~= 0 then b = b | MOD_WIN end
  return b
end

local function new_view() return { lo = 0, hi = 1 } end

-- Garde la vue dans 0..1, d'au moins MIN_SPAN.
local function set_view(view, lo, hi)
  local span = clamp(hi - lo, MIN_SPAN, 1)
  if lo < 0 then lo = 0 end
  if lo + span > 1 then lo = 1 - span end
  view.lo, view.hi = lo, lo + span
end

local function zoom_view(view, factor, anchor)
  local span = view.hi - view.lo
  local new_span = clamp(span * factor, MIN_SPAN, 1)
  local a = span > 0 and (anchor - view.lo) / span or 0.5
  set_view(view, anchor - a * new_span, anchor - a * new_span + new_span)
end

-- Cadre la vue sur des valeurs (0..1), avec une marge.
local function fit_view(view, lo, hi)
  if not lo then view.lo, view.hi = 0, 1; return end
  local span = math.max(hi - lo, MIN_SPAN)
  local margin = span * 0.08
  local mid = (lo + hi) * 0.5
  set_view(view, mid - span * 0.5 - margin, mid + span * 0.5 + margin)
end

-- Les gestes de zoom / scroll vertical sur un graphe : la molette quand la
-- souris est dessus, les touches quand la fenêtre a le focus. Le zoom se fait
-- autour de la souris (ou du milieu de la vue).
local function view_input(ctx, view, m, hovered)
  view_keys = view_keys or build_view_keys()
  local K = view_keys
  local mods = imgui_mods(ctx)
  local _, my = ImGui.GetMousePos(ctx)
  local anchor = hovered and clamp(m.yv(my), 0, 1) or (view.lo + view.hi) * 0.5

  if hovered then
    local wheel = ImGui.GetMouseWheel(ctx)
    if wheel ~= 0 then
      local done = false
      for _, g in ipairs(K.zoom_wheel) do
        if not done and g.mods == mods then
          local d = g.reversed and -wheel or wheel
          zoom_view(view, ZOOM_STEP ^ (-d), anchor)
          done = true
        end
      end
      for _, g in ipairs(K.scroll_wheel) do
        if not done and g.mods == mods then
          local d = g.reversed and -wheel or wheel
          local span = view.hi - view.lo
          set_view(view, view.lo + d * span * 0.1, view.hi + d * span * 0.1)
          done = true
        end
      end
    end
  end

  local focus = sym('FocusedFlags_RootAndChildWindows') or 0
  if ImGui.IsWindowFocused(ctx, focus) and not ImGui.IsAnyItemActive(ctx) then
    for _, g in ipairs(K.zoom_in) do
      if g.mods == mods and ImGui.IsKeyPressed(ctx, g.key, true) then zoom_view(view, 1 / ZOOM_STEP, anchor) end
    end
    for _, g in ipairs(K.zoom_out) do
      if g.mods == mods and ImGui.IsKeyPressed(ctx, g.key, true) then zoom_view(view, ZOOM_STEP, anchor) end
    end
  end
end

-- Les lignes horizontales de la grille, adaptées au zoom : le plus grand
-- pas (en `unit`es) qui en montre au moins trois. Valeurs 0..1.
local function grid_values(m, unit, steps)
  local pick = steps[#steps]
  for _, st in ipairs(steps) do
    local n = math.floor(m.vhi * unit / st) - math.ceil(m.vlo * unit / st) + 1
    if n >= 3 then pick = st; break end
  end
  local out = {}
  for k = math.ceil(m.vlo * unit / pick), math.floor(math.min(m.vhi, 1) * unit / pick) do
    out[#out + 1] = k * pick / unit
  end
  return out, pick
end

local function draw_hlines(dl, m, values)
  for _, v in ipairs(values) do
    local y = m.vy(v)
    ImGui.DrawList_AddLine(dl, m.cx + m.pad_x, y, m.cx + m.w - m.pad_x, y, P.stroke, 1.0)
  end
end

-- Le texte d'aide d'un graphe, et "Fit to Display" calé à droite.
local FIT_LABEL = 'Fit to Display'
local function hint_row(ctx, id, w, hint)
  local x0 = ImGui.GetCursorPosX(ctx)
  ImGui.AlignTextToFramePadding(ctx)
  text_coloured(ctx, P.faint, hint)
  local bw = ImGui.CalcTextSize(ctx, FIT_LABEL) + 20
  ImGui.SameLine(ctx, 0, SPACING)
  ImGui.SetCursorPosX(ctx, math.max(ImGui.GetCursorPosX(ctx), x0 + w - bw))
  local pressed = solid_button(ctx, FIT_LABEL .. '##' .. id, bw, 0)
  tip(ctx, 'Zooms the graph vertically onto the data. The zoom is shared by both tabs; zoom by hand with your MIDI editor vertical zoom shortcuts.')
  return pressed
end

return new_view, set_view, fit_view, view_input, grid_values, draw_hlines, hint_row
end)()

-- Le fond d'un graphe, ses lignes horizontales (valeurs 0..1), et un
-- message centré quand il n'y a rien à montrer.
local function canvas_bg(ctx, dl, cx, cy, w, h, message)
  ImGui.DrawList_AddRectFilled(dl, cx, cy, cx + w, cy + h, P.surface, 10.0)
  ImGui.DrawList_AddRect(dl, cx, cy, cx + w, cy + h, P.stroke, 10.0)
  if message then
    local tw, th = ImGui.CalcTextSize(ctx, message)
    ImGui.DrawList_AddText(dl, cx + (w - tw) * 0.5, cy + (h - th) * 0.5, P.faint, message)
  end
end

-- L'édition des nœuds d'une forme, commune aux deux graphes. `base_at(t)`
-- est la ligne sur laquelle les nœuds sont posés. Les deux nœuds des bords
-- ne bougent qu'en hauteur. Retourne changed, released, hover_idx.
local function node_editor(ctx, state, nodes, m, base_at, hovered)
  local changed, released = false, false
  local mx, my = ImGui.GetMousePos(ctx)
  local function node_y(node) return m.vy(clamp(base_at(node.t) + node.d, 0, 1)) end

  local hover_idx = nil
  if hovered and not state.drag then
    local best = NODE_HIT * NODE_HIT
    for i, node in ipairs(nodes) do
      local dx, dy = mx - m.tx(node.t), my - node_y(node)
      local d2 = dx * dx + dy * dy
      if d2 <= best then best, hover_idx = d2, i end
    end
  end

  -- LA BARRE (designer, 2026-11-16) : hors d'un nœud, près de la ligne, on
  -- attrape le segment sous la souris -- ses deux nœuds bougent ensemble,
  -- en hauteur. Sur la ligne plate de départ : toute la barre.
  local seg = nil
  if hovered and not hover_idx and not state.drag and #nodes >= 2 then
    local t = clamp(m.xt(mx), m.t0, m.t1)
    local f = make_interp(nodes)
    if math.abs(my - m.vy(clamp(base_at(t) + f(t), 0, 1))) <= NODE_HIT then
      seg = #nodes - 1
      for i = 1, #nodes - 1 do
        if t <= nodes[i + 1].t then seg = i; break end
      end
      local resize_ns = sym('MouseCursor_ResizeNS')
      if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
    end
  end

  if hovered and ImGui.IsMouseDoubleClicked(ctx, 0) then
    state.drag = nil
    if hover_idx then
      nodes[hover_idx].d = 0
    else
      local t = clamp(m.xt(mx), m.t0, m.t1)
      if t > m.t0 and t < m.t1 then
        local at = #nodes
        for i = 1, #nodes - 1 do
          if t > nodes[i].t and t < nodes[i + 1].t then at = i + 1; break end
        end
        table.insert(nodes, at, { t = t, d = clamp(m.yv(my) - base_at(t), -1, 1) })
      end
    end
    changed, released = true, true
  elseif hovered and ImGui.IsMouseClicked(ctx, 0) and (ImGui.GetKeyMods(ctx) & ImGui.Mod_Alt) ~= 0 then
    -- Alt : toute la forme d'un bloc, où qu'on clique.
    local backup = {}
    for i, node in ipairs(nodes) do backup[i] = node.d end
    state.drag = { nodes = nodes, move_all = true, sv = m.yv(my), backup = backup, moved = false }
  elseif hovered and hover_idx and ImGui.IsMouseClicked(ctx, 0) then
    state.drag = { nodes = nodes, index = hover_idx, moved = false }
  elseif seg and ImGui.IsMouseClicked(ctx, 0) then
    local backup = {}
    for i, node in ipairs(nodes) do backup[i] = node.d end
    state.drag = { nodes = nodes, move_all = true, only = { [seg] = true, [seg + 1] = true },
                   sv = m.yv(my), backup = backup, moved = false }
  elseif hovered and hover_idx and ImGui.IsMouseClicked(ctx, 1)
         and hover_idx > 1 and hover_idx < #nodes then
    table.remove(nodes, hover_idx)
    hover_idx = nil
    changed, released = true, true
  end

  local drag = state.drag
  if drag and drag.nodes == nodes and drag.move_all then
    if ImGui.IsMouseDown(ctx, 0) then
      local resize_ns = sym('MouseCursor_ResizeNS')
      if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
      local delta = m.yv(my) - drag.sv
      if delta ~= drag.delta then
        for i, node in ipairs(nodes) do
          if not drag.only or drag.only[i] then node.d = clamp((drag.backup[i] or node.d) + delta, -1, 1) end
        end
        drag.delta, drag.moved, changed = delta, true, true
      end
    else
      released = drag.moved
      state.drag = nil
    end
  elseif drag and drag.nodes == nodes then
    local node = nodes[drag.index]
    if node and ImGui.IsMouseDown(ctx, 0) then
      local t = node.t
      if drag.index > 1 and drag.index < #nodes then
        local eps = (m.t1 - m.t0) * 0.002
        t = clamp(m.xt(mx), nodes[drag.index - 1].t + eps, nodes[drag.index + 1].t - eps)
      end
      local d = clamp(m.yv(my) - base_at(t), -1, 1)
      if t ~= node.t or d ~= node.d then
        node.t, node.d = t, d
        drag.moved, changed = true, true
      end
      hover_idx = drag.index
    else
      released = drag.moved
      state.drag = nil
    end
  elseif drag then
    state.drag = nil
  end

  return changed, released, hover_idx
end

-- La ligne de base (grise, si la forme est modifiée), la forme (accent),
-- et les nœuds.
local function draw_shape(dl, m, nodes, base_at, hover_idx)
  local flat = shape_is_flat(nodes)
  local f = make_interp(nodes)
  local steps = math.max(2, math.floor(m.iw / 2))
  local px, pb, ps
  for i = 0, steps do
    local t = m.t0 + (m.t1 - m.t0) * i / steps
    local x = m.tx(t)
    local base = base_at(t)
    local b = m.vy(clamp(base, 0, 1))
    local s = m.vy(clamp(base + f(t), 0, 1))
    if px then
      if not flat then ImGui.DrawList_AddLine(dl, px, pb, x, b, P.faint, 1.0) end
      ImGui.DrawList_AddLine(dl, px, ps, x, s, P.accent, 2.0)
    end
    px, pb, ps = x, b, s
  end
  for i, node in ipairs(nodes) do
    local x, y = m.tx(node.t), m.vy(clamp(base_at(node.t) + node.d, 0, 1))
    if i == hover_idx then
      ImGui.DrawList_AddCircleFilled(dl, x, y, NODE_R + 1.5, P.accent)
      ImGui.DrawList_AddCircle(dl, x, y, NODE_R + 3.5, P.text, 0, 1.5)
    else
      ImGui.DrawList_AddCircleFilled(dl, x, y, NODE_R, P.accent)
      ImGui.DrawList_AddCircle(dl, x, y, NODE_R, P.bg, 0, 1.5)
    end
  end
end

local HINT = 'Drag a node or the line  ·  Alt+drag: move all  ·  Double-click: add / zero  ·  Right-click: delete'

----------------------------------------------------------------------------
-- Interface : Envelopes
----------------------------------------------------------------------------

-- La tendance de la lane, une valeur par pixel : la moyenne des tendances
-- des segments qui couvrent ce temps, interpolée à travers les trous.
local function lane_base(L, t0, t1, npx)
  local sum, cnt = {}, {}
  local span = t1 - t0
  for _, seg in ipairs(L.segs) do
    local t, tr = seg.t, seg.trend
    if t and tr then
      if #t == 1 then
        local px = math.floor((t[1] - t0) / span * (npx - 1) + 0.5)
        sum[px], cnt[px] = (sum[px] or 0) + tr[1], (cnt[px] or 0) + 1
      end
      for k = 1, #t - 1 do
        local xa = (t[k] - t0) / span * (npx - 1)
        local xb = (t[k + 1] - t0) / span * (npx - 1)
        for px = math.ceil(xa), math.floor(xb) do
          local s = xb > xa and (px - xa) / (xb - xa) or 0
          sum[px] = (sum[px] or 0) + tr[k] + (tr[k + 1] - tr[k]) * s
          cnt[px] = (cnt[px] or 0) + 1
        end
      end
    end
  end
  local base, known = {}, {}
  for px = 0, npx - 1 do
    if cnt[px] then base[px] = sum[px] / cnt[px]; known[#known + 1] = px end
  end
  if #known == 0 then
    for px = 0, npx - 1 do base[px] = 0 end
    return base
  end
  for px = 0, known[1] - 1 do base[px] = base[known[1]] end
  for px = known[#known] + 1, npx - 1 do base[px] = base[known[#known]] end
  for i = 1, #known - 1 do
    local a, b = known[i], known[i + 1]
    for px = a + 1, b - 1 do
      base[px] = base[a] + (base[b] - base[a]) * (px - a) / (b - a)
    end
  end
  return base
end

local env_editor = {}
local range_editor_state = {}
-- LA vue verticale (le zoom), une seule pour les deux onglets et toutes
-- les lanes : on zoome une fois, on retrouve le même cadrage partout.
local shared_view = new_view()

-- Remplace la partie de la polyligne entre ta et tb par le segment
-- (ta, va) -> (tb, vb) : un trait à main levée en est une suite, une
-- droite un seul.
local function put_segment(pts, ta, va, tb, vb)
  if tb < ta then ta, va, tb, vb = tb, vb, ta, va end
  for i = #pts, 1, -1 do
    if pts[i].t >= ta - 1e-9 and pts[i].t <= tb + 1e-9 then table.remove(pts, i) end
  end
  pts[#pts + 1] = { t = ta, v = va }
  if tb - ta > 1e-9 then pts[#pts + 1] = { t = tb, v = vb } end
  table.sort(pts, function(a, b) return a.t < b.t end)
end

local function copy_pts(pts)
  local out = {}
  for i, p in ipairs(pts) do out[i] = { t = p.t, v = p.v } end
  return out
end

-- Le dessin des limites. Glisser dessine la limite la plus proche de la
-- souris ; Shift + glisser trace une droite depuis le point de départ ;
-- double-clic remet la plus proche à sa droite d'origine.
-- Retourne changed, released, et la limite sous la souris.
local function range_editor(ctx, state, R, m, hovered, grid_snap)
  local mx, my = ImGui.GetMousePos(ctx)
  local t = clamp(m.xt(mx), m.t0, m.t1)
  local v = clamp(m.yv(my), 0, 1)
  if grid_snap then t, v = grid_snap(t, v) end
  local changed, released = false, false
  local function nearest()
    local df = math.abs(v - poly_at(R.floor, t))
    local dc = math.abs(v - poly_at(R.ceil, t))
    return dc <= df and 'ceil' or 'floor'
  end
  -- LA BANDE : entre les deux limites, à plus de BAND_GRAB px de chacune.
  -- Le curseur y devient une flèche haut / bas, et glisser déplace les deux
  -- limites ensemble ; près d'une limite, on la dessine.
  local BAND_GRAB = 8
  local yf, yc = m.vy(poly_at(R.floor, t)), m.vy(poly_at(R.ceil, t))
  local top, bottom = math.min(yf, yc), math.max(yf, yc)
  -- Shift / Ctrl / Alt gardent leur sens partout : la bande ne vaut que sans eux.
  local no_mods = (ImGui.GetKeyMods(ctx) & (ImGui.Mod_Shift | ImGui.Mod_Ctrl | ImGui.Mod_Alt)) == 0
  local in_band = hovered and no_mods and my > top + BAND_GRAB and my < bottom - BAND_GRAB
  local near = hovered and (in_band and 'both' or nearest()) or nil
  local resize_ns = sym('MouseCursor_ResizeNS')
  if in_band and not state.draw and resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end

  if hovered and ImGui.IsMouseDoubleClicked(ctx, 0) then
    state.draw = nil
    if in_band then
      local fresh = default_limits({ t0 = m.t0, t1 = m.t1, lo = R.lo, hi = R.hi })
      R.floor, R.ceil = fresh.floor, fresh.ceil
    else
      local which = nearest()
      local value = which == 'ceil' and R.hi or R.lo
      R[which] = { { t = m.t0, v = value }, { t = m.t1, v = value } }
    end
    changed, released = true, true
  elseif in_band and ImGui.IsMouseClicked(ctx, 0) then
    state.draw = { R = R, both = true, sv = m.yv(my),
                   floor0 = copy_pts(R.floor), ceil0 = copy_pts(R.ceil) }
  elseif hovered and ImGui.IsMouseClicked(ctx, 0) then
    local which = nearest()
    local mods = ImGui.GetKeyMods(ctx)
    local shift = (mods & ImGui.Mod_Shift) ~= 0
    local alt = (mods & ImGui.Mod_Alt) ~= 0
    state.draw = { R = R, which = which, straight = shift, at = t, av = v, lt = t, lv = v,
                   backup = copy_pts(R[which]), move = alt, sv = m.yv(my) }
    if not alt then
      put_segment(R[which], t, v, t, v)
      changed = true
    end
  end

  local d = state.draw
  if d and d.R == R and d.both then
    -- Les deux limites ensemble, de ce que la souris a bougé.
    if ImGui.IsMouseDown(ctx, 0) then
      if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
      local delta = m.yv(my) - d.sv
      if delta ~= d.delta then
        local fl, ce = copy_pts(d.floor0), copy_pts(d.ceil0)
        for _, p in ipairs(fl) do p.v = p.v + delta end
        for _, p in ipairs(ce) do p.v = p.v + delta end
        R.floor, R.ceil = fl, ce
        d.delta, changed = delta, true
      end
      near = 'both'
    else
      released = d.delta ~= nil
      state.draw = nil
    end
  elseif d and d.R == R and d.move then
    if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
    -- Alt : toute la limite d'un bloc, de ce que la souris a bougé.
    if ImGui.IsMouseDown(ctx, 0) then
      local delta = m.yv(my) - d.sv
      if delta ~= d.delta then
        local pts = copy_pts(d.backup)
        for _, p in ipairs(pts) do p.v = p.v + delta end
        R[d.which] = pts
        d.delta, changed = delta, true
      end
      near = d.which
    else
      released = d.delta ~= nil
      state.draw = nil
    end
  elseif d and d.R == R then
    if ImGui.IsMouseDown(ctx, 0) then
      -- Ctrl : une ligne horizontale, à la hauteur où Ctrl a été pressé.
      local ctrl = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Ctrl) ~= 0
      if ctrl and not d.hlock then
        d.hlock = { t = d.lt, v = d.lv, backup = copy_pts(R[d.which]) }
      elseif not ctrl and d.hlock then
        -- Ctrl relâché : le dessin libre (ou la droite) repart de là.
        d.at, d.av = d.lt, d.lv
        d.backup = copy_pts(R[d.which])
        d.hlock = nil
      end
      if d.hlock then
        if t ~= d.lt then
          local pts = copy_pts(d.hlock.backup)
          put_segment(pts, d.hlock.t, d.hlock.v, t, d.hlock.v)
          R[d.which] = pts
          d.lt, d.lv = t, d.hlock.v
          changed = true
        end
      elseif t ~= d.lt or v ~= d.lv then
        if d.straight then
          local pts = copy_pts(d.backup)
          put_segment(pts, d.at, d.av, t, v)
          R[d.which] = pts
        else
          put_segment(R[d.which], d.lt, d.lv, t, v)
        end
        d.lt, d.lv = t, v
        changed = true
      end
      near = d.which
    else
      released = true
      state.draw = nil
    end
  elseif d then
    state.draw = nil
  end
  return changed, released, near
end

-- La bande entre plancher et plafond, et les deux limites. `strong` en mode
-- Range ; sinon discrètes, et seulement si elles ont été dessinées.
local function draw_limits(dl, m, R, near, strong)
  if not R or (not strong and limits_are_flat(R)) then return end
  local band = with_alpha(P.accent, strong and 0x1A or 0x0C)
  local steps = math.max(2, math.floor(m.iw / 3))
  local px, pf, pc
  for i = 0, steps do
    local t = m.t0 + (m.t1 - m.t0) * i / steps
    local x = m.tx(t)
    local yf = m.vy(clamp(poly_at(R.floor, t), 0, 1))
    local yc = m.vy(clamp(poly_at(R.ceil, t), 0, 1))
    if px then ImGui.DrawList_AddQuadFilled(dl, px, pc, x, yc, x, yf, px, pf, band) end
    px, pf, pc = x, yf, yc
  end
  if strong and not limits_are_flat(R) then
    -- La plage d'origine, en repère.
    for _, v in ipairs({ R.lo, R.hi }) do
      local y = m.vy(v)
      ImGui.DrawList_AddLine(dl, m.tx(m.t0), y, m.tx(m.t1), y, P.stroke_strong, 1.0)
    end
  end
  for _, which in ipairs({ 'floor', 'ceil' }) do
    local pts = R[which]
    local col, th
    if strong then
      local lit = near == which or near == 'both'
      col, th = lit and P.text or P.accent, lit and 2.0 or 1.5
    else
      col, th = with_alpha(P.muted, 0x90), 1.0
    end
    for i = 1, #pts - 1 do
      ImGui.DrawList_AddLine(dl, m.tx(pts[i].t), m.vy(clamp(pts[i].v, 0, 1)),
                             m.tx(pts[i + 1].t), m.vy(clamp(pts[i + 1].v, 0, 1)), col, th)
    end
  end
end

-- Un slider horizontal qui porte son nom dans son texte ("Amount 40 %"),
-- remis à `default` au double-clic. Retourne changed, released, valeur.
local function named_slider(ctx, id, w, value, lo, hi, fmt, default)
  ImGui.SetNextItemWidth(ctx, w)
  local c, v = ImGui.SliderDouble(ctx, id, value, lo, hi, fmt)
  local r = ImGui.IsItemDeactivatedAfterEdit(ctx)
  if ImGui.IsItemHovered(ctx) and ImGui.IsMouseDoubleClicked(ctx, 0) then
    v, c, r = default, true, true
  end
  return c, r, v
end

local PATTERN_PAD_X, PATTERN_PAD_Y = 12, 10

local function pattern_module_height(ctx, rows)
  rows = rows or 2
  return 2 * PATTERN_PAD_Y + ImGui.GetTextLineHeight(ctx) + rows * ImGui.GetFrameHeight(ctx) + rows * SPACING
end

-- LA GRILLE DU TEMPS (designer, 2026-11-21) : les mesures, leurs groupes
-- et leurs temps (s'il y a la place), comme le graphe des vélocités ; et,
-- quand le pattern joue sur la lane (ou que sa fenêtre est ouverte), ses
-- pas -- le début de chaque cycle plus marqué -- et leur niveau en bande
-- au pied du graphe.
local function env_time_grid(dl, m, L)
  local top, bot = m.cy + PAD_Y * 0.5, m.cy + m.h - PAD_Y * 0.5
  local function visible(t) return t >= m.t0 - 1e-6 and t <= m.t1 + 1e-6 end

  local grid = env_step_grid()
  local on = (ep_amount[L.key] or 0) > 0 or VPAT.env_ui.open
  if on and #grid > 1 then
    local levels = params.epat.levels
    local px = m.iw / math.max(1, (m.t1 - m.t0)) * (grid[2].t - grid[1].t)   -- largeur d'un pas
    local strip = 6
    for j, st in ipairs(grid) do
      local nxt = grid[j + 1]
      local t2 = nxt and nxt.t or snap.t_end
      if t2 >= m.t0 and st.t <= m.t1 then
        local x1, x2 = m.tx(math.max(st.t, m.t0)), m.tx(math.min(t2, m.t1))
        if st.k == 0 or px >= 4 then
          ImGui.DrawList_AddLine(dl, m.tx(st.t), top, m.tx(st.t), bot,
                                 with_alpha(P.accent, st.k == 0 and 0x70 or 0x30), 1.0)
        end
        local lvl = levels[st.k + 1] or 0
        if x2 - x1 >= 1 then
          ImGui.DrawList_AddRectFilled(dl, x1, bot - strip * lvl, math.max(x1 + 1, x2 - (px >= 4 and 1 or 0)), bot,
                                       with_alpha(P.accent, math.floor(0x40 + 0x80 * lvl)))
        end
      end
    end
  end

  L.bgrid = L.bgrid or bar_grid(L.t0, L.t1)
  local show_beats = #L.bgrid > 0 and m.iw / #L.bgrid >= 6
  for _, g in ipairs(L.bgrid) do
    if visible(g.t) and (g.level > 0 or show_beats) then
      local x = m.tx(g.t)
      local col = g.level == 2 and P.stroke_strong or (g.level == 1 and with_alpha(P.stroke_strong, 0x90) or P.stroke)
      ImGui.DrawList_AddLine(dl, x, top, x, bot, col, g.level == 2 and 1.5 or 1.0)
    end
  end
end

local function env_canvas(ctx, w, h)
  ImGui.InvisibleButton(ctx, '##env_canvas', w, h)
  local hovered = ImGui.IsItemHovered(ctx)
  local cx, cy = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)

  local L = snap and current_lane and snap.lane_by_key[current_lane]
  local message = nil
  if not L then message = snap and 'Select CC points to see their shape' or 'Open a MIDI editor' end
  canvas_bg(ctx, dl, cx, cy, w, h, message)
  if not L then return false, false end

  local nodes = shapes[L.key]
  local view = shared_view
  local m = make_map(cx, cy, w, h, L.t0, L.t1, nil, view)
  view_input(ctx, view, m, hovered)
  ImGui.DrawList_PushClipRect(dl, cx + 1, cy + 1, cx + w - 1, cy + h - 1, true)
  draw_hlines(dl, m, (grid_values(m, 1, { 0.25, 0.125, 0.0625, 0.03125, 0.015625, 0.0078125 })))
  env_time_grid(dl, m, L)
  local npx = math.max(2, math.floor(m.iw) + 1)
  local base = lane_base(L, m.t0, m.t1, npx)
  local function base_at(t)
    return base[clamp(math.floor((t - m.t0) / (m.t1 - m.t0) * (npx - 1) + 0.5), 0, npx - 1)]
  end

  local R = ranges[L.key]
  local range_mode = ui.env_mode == 'range'
  local changed, released, hover_idx, near
  if range_mode then
    changed, released, near = range_editor(ctx, range_editor_state, R, m, hovered)
  else
    changed, released, hover_idx = node_editor(ctx, env_editor, nodes, m, base_at, hovered)
  end

  draw_limits(dl, m, R, near, range_mode)
  for _, seg in ipairs(L.segs) do
    local col = with_alpha(channel_colour(seg.chan), 0xB0)
    for k = 1, #seg.t do
      if (not seg.keep or seg.keep[k]) and not (seg.only and k > 1 and k < #seg.t) then
        ImGui.DrawList_AddCircleFilled(dl, m.tx(seg.t[k]), m.vy(seg.out[k]), 1.7, col)
      end
    end
    -- Les points ajoutés aux bords des pas : cerclés.
    for _, x in ipairs(seg.extra or {}) do
      ImGui.DrawList_AddCircle(dl, m.tx(x.t), m.vy(x.v), 2.4, col, 0, 1.0)
    end
  end
  if not range_mode then draw_shape(dl, m, nodes, base_at, hover_idx) end
  ImGui.DrawList_PopClipRect(dl)
  return changed, released
end

-- Fit to Display : la vue de la lane cadrée sur ses points (et, en mode
-- Range, sur les limites dessinées).
local function fit_env()
  local L = snap and current_lane and snap.lane_by_key[current_lane]
  if not L then return end
  local lo, hi
  local function take(v) lo, hi = math.min(lo or v, v), math.max(hi or v, v) end
  for _, seg in ipairs(L.segs) do
    for k = 1, #(seg.out or {}) do take(seg.out[k]) end
  end
  local R = ranges[L.key]
  if ui.env_mode == 'range' and R then
    for _, p in ipairs(R.floor) do take(p.v) end
    for _, p in ipairs(R.ceil) do take(p.v) end
  end
  fit_view(shared_view, lo, hi)
end

-- La barre au-dessus du graphe : les lanes à gauche ; à droite, deux
-- contrôles segmentés, chacun titré :
--   Edit  [ Shape | Limits ]     Limits  [ Rescale | Clip ]
-- le second grisé quand l'outil n'est pas Limits (la barre ne saute pas).
local EDIT_MODES = {
  { key = 'shape', label = 'Shape',
    tip = 'Reshape the overall curve with nodes. Each point keeps its distance to the curve, so the detail (vibrato...) is kept.' },
  { key = 'range', label = 'Limits',
    tip = 'Draw a floor and a ceiling for the points.\nNear a limit, drag: freehand  ·  Shift: straight line  ·  Ctrl: horizontal  ·  Alt: move the whole limit.\nBetween the limits, drag: move both together.' },
}
local RANGE_OPS = {
  { key = 'scale', label = 'Rescale',
    tip = 'Squash or expand: the whole original range is remapped between the floor and the ceiling.' },
  { key = 'clamp', label = 'Clip',
    tip = 'Only the points beyond a limit are pulled back onto it. The others do not move.' },
}
local CAPTION_GAP = 6

local function caption(ctx, s)
  ImGui.AlignTextToFramePadding(ctx)
  text_coloured(ctx, P.muted, s)
  ImGui.SameLine(ctx, 0, CAPTION_GAP)
end

local function env_lane_bar(ctx, right_w)
  local start_x = ImGui.GetCursorPosX(ctx)
  if not snap or #snap.lanes == 0 then
    ImGui.AlignTextToFramePadding(ctx)
    text_coloured(ctx, P.faint, 'No lane')
  else
    for i, L in ipairs(snap.lanes) do
      if i > 1 then ImGui.SameLine(ctx, 0, 4) end
      local edited = not shape_is_flat(shapes[L.key]) or not limits_are_flat(ranges[L.key])
                     or (ep_amount[L.key] or 0) > 0
      if solid_button(ctx, L.name .. (edited and ' *' or '') .. '##lane' .. L.key, 0, 0, L.key == current_lane) then
        current_lane = L.key
      end
      tip(ctx, 'Show and edit this lane.' .. (edited and '\n* : its shape, limits or pattern were changed.' or ''))
    end
  end

  local edit_w = ImGui.CalcTextSize(ctx, 'Edit') + CAPTION_GAP + segmented_width(ctx, EDIT_MODES)
  local ops_w = ImGui.CalcTextSize(ctx, 'Limits') + CAPTION_GAP + segmented_width(ctx, RANGE_OPS)
  ImGui.SameLine(ctx, 0, 0)
  ImGui.SetCursorPosX(ctx, math.max(ImGui.GetCursorPosX(ctx) + PANEL_GAP,
                                    start_x + right_w - edit_w - PANEL_GAP - ops_w))
  local changed = false
  caption(ctx, 'Edit')
  local picked = segmented(ctx, 'edit', EDIT_MODES, ui.env_mode, true)
  if picked then ui.env_mode = picked end

  ImGui.SameLine(ctx, 0, PANEL_GAP)
  local range_mode = ui.env_mode == 'range'
  if not range_mode then ImGui.BeginDisabled(ctx) end
  caption(ctx, 'Limits')
  if not range_mode then ImGui.EndDisabled(ctx) end
  picked = segmented(ctx, 'rangeop', RANGE_OPS, params.range_op, range_mode)
  if picked then params.range_op, changed = picked, true end
  return changed
end

local HINT_RANGE = 'Near a limit: draw it (Shift straight, Ctrl flat, Alt move)  ·  Between: move both  ·  Double-click: reset'

local function env_status()
  if not snap then return 'Open a MIDI editor' end
  if snap.count == 0 then return 'Select CC points' end
  local s = string.format('%d points  ·  %d curve%s', snap.count, snap.curves, snap.curves > 1 and 's' or '')
  if snap.out_count ~= snap.count then s = s .. string.format('  ·  %d left', snap.out_count) end
  if (snap.added or 0) > 0 then s = s .. string.format('  ·  +%d added', snap.added) end
  return s
end

-- LE MODULE PATTERN des Envelopes (designer, 2026-11-21) : un pattern
-- rythmique sur les points de la lane affichée, édité dans la même fenêtre
-- que le pattern de vélocité (cercles euclidiens, rangée de pas, cycle,
-- accents par signature). Les ppq ne bougent pas : chaque point prend le
-- niveau du pas où il tombe -- plus les points sont denses, plus les
-- marches sont nettes.
--   [Steps...] [Scale | Replace]  [Amount ............]
--   [Low ...... | High ......]    [Glide ............]
local ENV_PAT_MODES = {
  { key = 'mul', label = 'Scale',
    tip = 'The curve is multiplied by the level of each step, between Low and High: a gate (tremolo, trance gate) that keeps the playing inside each step.' },
  { key = 'set', label = 'Replace',
    tip = 'Each point takes the level of its step, between Low and High: the curve becomes the pattern.' },
}

local function env_pattern_module(ctx, w, enabled)
  local any_c, any_r = false, false
  local L = snap and current_lane and snap.lane_by_key[current_lane]
  local nc, nv = push_lists(ctx,
    { { 'Col_ChildBg', P.surface }, { 'Col_Border', P.stroke } },
    { { 'StyleVar_WindowPadding', { PATTERN_PAD_X, PATTERN_PAD_Y } }, { 'StyleVar_ChildBorderSize', { 1.0 } } })
  local child_flags = (sym('ChildFlags_Borders') or sym('ChildFlags_Border') or 0)
                    | (sym('ChildFlags_AlwaysUseWindowPadding') or 0)
  local window_flags = ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse
  local visible = ImGui.BeginChild(ctx, '##env_pattern', w, pattern_module_height(ctx, 3), child_flags, window_flags)
  if visible then
    local inner_w = ImGui.GetContentRegionAvail(ctx)
    local x0 = ImGui.GetCursorPosX(ctx)

    text_coloured(ctx, P.text, 'Pattern')
    ImGui.SameLine(ctx, 0, 10)
    local sig = snap and snap.num and (snap.num .. '/' .. snap.denom)
    text_coloured(ctx, P.faint, 'Rhythmic steps' .. (L and (' on ' .. L.name) or '') .. (sig and ('  ·  ' .. sig) or ''))

    -- Ligne 1 : la fenêtre des pas, le mode, combien il s'applique.
    local S = VPAT.env_ui
    if solid_button(ctx, 'Steps...##envpat', 0, 0, S.open) then
      S.open = not S.open
      if S.open then
        local mx, my = ImGui.GetMousePos(ctx)
        ImGui.SetNextWindowPos(ctx, mx + 20, my - 520, sym('Cond_FirstUseEver') or 0)
      end
    end
    tip(ctx, 'Opens the pattern in its own window: up to 4 Euclidean circles with their weight (as the Velocity pattern), the cycle, the usual accents of each time signature, and a row of steps to draw by hand.')
    ImGui.SameLine(ctx, 0, SPACING)
    local picked = segmented(ctx, 'envpatmode', ENV_PAT_MODES, params.ep_mode, true)
    if picked and picked ~= params.ep_mode then params.ep_mode, any_c, any_r = picked, true, true end
    ImGui.SameLine(ctx, 0, SPACING)
    if not L then ImGui.BeginDisabled(ctx) end
    local amt = L and ep_amount[L.key] or 0
    local c, r, v = named_slider(ctx, '##envpat_amount', math.max(60, x0 + inner_w - ImGui.GetCursorPosX(ctx)),
                                 amt * 100, 0, 100, 'Amount %.0f %%', 0)
    tip(ctx, 'How much of the pattern is applied to this lane (each lane has its own): 0 % keeps the curve, 100 % is the full pattern.\nDouble-click: 0.')
    if c and L then ep_amount[L.key], any_c = v / 100, true end
    any_r = any_r or r
    if not L then ImGui.EndDisabled(ctx) end

    -- Ligne 2 : la plage des pas, et le glissé d'un pas au suivant.
    local range_w = math.floor(inner_w * 0.45)
    ImGui.SetNextItemWidth(ctx, range_w)
    local replace = params.ep_mode == 'set'
    local rc, lo, hi = ImGui.DragIntRange2(ctx, '##envpatrange', math.floor(params.ep_low * 100 + 0.5),
                                           math.floor(params.ep_high * 100 + 0.5), 0.5, 0, 100,
                                           'Low %d %%', 'High %d %%')
    tip(ctx, replace and 'The value of the weakest (Low) and strongest (High) steps, in % of the lane.'
                    or 'The gain of the weakest (Low) and strongest (High) steps: Low 0 % silences the empty steps, 100 % leaves the curve as it is.')
    if rc then params.ep_low, params.ep_high, any_c = clamp(lo, 0, 100) / 100, clamp(hi, 0, 100) / 100, true end
    if ImGui.IsItemDeactivatedAfterEdit(ctx) then any_r = true end
    ImGui.SameLine(ctx, 0, SPACING)
    if solid_button(ctx, 'Edges##envpatedges', 0, 0, params.ep_edges) then
      params.ep_edges, any_c, any_r = not params.ep_edges, true, true
    end
    tip(ctx, 'Adds points at the edges of the steps, where the level changes: two for a hard step (one just before the edge, one on it), the glide with Glide. Without them, sparse curves do not make clean steps.\nThe added points are written only while the pattern is applied (Amount above 0); Commit keeps them.')
    ImGui.SameLine(ctx, 0, SPACING)
    c, r, v = named_slider(ctx, '##envpat_glide', math.max(60, x0 + inner_w - ImGui.GetCursorPosX(ctx)),
                           params.ep_glide * 100, 0, 100, 'Glide %.0f %%', 0)
    tip(ctx, 'How the steps join: 0 % hard steps (a gate), more glides from one step to the next at the end of each step, 100 % a smooth wave.\nDouble-click: 0.')
    if c then params.ep_glide, any_c = v / 100, true end
    any_r = any_r or r

    -- Ligne 3 : du hasard autour des niveaux, et son tirage.
    local reroll_w = ImGui.CalcTextSize(ctx, 'Reroll') + 20
    local half_w = math.floor((inner_w - reroll_w - 2 * SPACING) / 2)
    c, r, v = named_slider(ctx, '##envpat_vary', half_w, params.ep_vary * 50, 0, 50, 'Vary ± %.0f %%', 0)
    tip(ctx, 'Every time a step comes back, its level moves at random, up to this much: the repeats are no longer identical. The whole step moves together.\nDouble-click: 0.')
    if c then params.ep_vary, any_c = v / 50, true end
    any_r = any_r or r
    ImGui.SameLine(ctx, 0, SPACING)
    c, r, v = named_slider(ctx, '##envpat_jitter', half_w, params.ep_jitter * 25, 0, 25, 'Jitter ± %.0f %%', 0)
    tip(ctx, 'Each point moves at random around its step level, up to this much: life inside the steps.\nDouble-click: 0.')
    if c then params.ep_jitter, any_c = v / 25, true end
    any_r = any_r or r
    ImGui.SameLine(ctx, 0, SPACING)
    ImGui.SetCursorPosX(ctx, x0 + inner_w - reroll_w)
    if solid_button(ctx, 'Reroll##envpat', reroll_w, 0) then
      params.ep_seed = (params.ep_seed % 9973) + 1
      any_c, any_r = true, true
    end
    tip(ctx, 'A new random draw for Vary and Jitter.')
  end
  ImGui.EndChild(ctx)
  pop_lists(ctx, nc, nv)
  return any_c and enabled, any_r and enabled
end

local function env_tab(ctx, avail_w, avail_h)
  local enabled = snap ~= nil and snap.count > 0
  local frame_h = ImGui.GetFrameHeight(ctx)
  local line_h = ImGui.GetTextLineHeight(ctx)
  local left_w = faders_width(ENV_FADERS)
  local any_c, any_r = false, false

  -- Colonne de gauche : faders, Keep edges, Reset.
  ImGui.BeginGroup(ctx)
  local fader_h = math.max(60, avail_h - 2 * line_h - 3 * frame_h - 5 * SPACING)
  local c, r = fader_row(ctx, ENV_FADERS, params, enabled, fader_h)
  any_c, any_r = any_c or c, any_r or r
  local cb, keep = ImGui.Checkbox(ctx, 'Keep edges', params.keep_edges)
  tip(ctx, 'The first and last point of each curve (note attack and release) are not moved by Smooth and Shape. Limits still apply to every point.')
  if cb then params.keep_edges, any_c, any_r = keep, true, true end

  -- La résolution : une grille de points, ajoutés (ou seuls, Only grid).
  local cur = ENV_RES[params.res]
  local preview = cur.qn and ('Resolution ' .. cur.label .. (params.res_only and ' (only)' or ' (+)')) or 'Resolution: Off'
  ImGui.SetNextItemWidth(ctx, left_w)
  if ImGui.BeginCombo(ctx, '##envres', preview) then
    for i, it in ipairs(ENV_RES) do
      if ImGui.Selectable(ctx, (it.qn and ('Every ' .. it.label) or 'Off (as written)') .. '##envres' .. i, i == params.res) then
        if i ~= params.res then params.res, any_c, any_r = i, true, true end
      end
    end
    ImGui.Separator(ctx)
    local oc, ov = ImGui.Checkbox(ctx, 'Only the grid (resample)', params.res_only)
    tip(ctx, 'The original points are removed (except the first and last of each curve): the curve is redrawn on the grid only. Lower than the playing: fewer points; higher: more.')
    if oc then
      params.res_only = ov
      if cur.qn then any_c, any_r = true, true end
    end
    local gc, gv = ImGui.Checkbox(ctx, 'Across gaps', params.res_gaps)
    tip(ctx, 'Also fills the gaps longer than 250 ms between the points of a curve (a sparse, hand-drawn curve), in straight lines from one point to the next. The step edges of the pattern too.\nIn MPE, turn it off to leave the silences between two notes of a channel empty.')
    if gc then
      params.res_gaps, any_c, any_r = gv, true, true
    end
    ImGui.EndCombo(ctx)
  end
  tip(ctx, 'Resolution: adds a point on every grid step (1/16, 1/32...) where the curve has none, between the first and last point of each curve, read on the curve. Shape, Pattern and Limits apply to them: a pattern makes clean steps even on a sparse curve.\nOption: only the grid (resample). Back to Off at each capture, like Thin; Commit keeps the points.')

  local half = math.floor((left_w - 4) / 2)
  local reset = solid_button(ctx, 'Reset##env', half, 0)
  tip(ctx, 'Back to the captured points: Smooth, Thin, resolution, shapes, limits and pattern amounts to zero.')
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, 'Commit##env', left_w - half - 4, 0) and enabled then commit('env') end
  tip(ctx, 'Keep the result as the new starting point: the controls go back to zero, and the next edits (Clip, Rescale, Smooth...) apply on top of it. The undo history keeps every step.')
  if reset then
    params.smooth, params.thin, params.res = 0.0, 0.0, 1
    for _, nodes in pairs(shapes) do
      for _, node in ipairs(nodes) do node.d = 0 end
    end
    if snap then
      for _, L in ipairs(snap.lanes) do ranges[L.key] = default_limits(L) end
    end
    for k in pairs(ep_amount) do ep_amount[k] = nil end
    any_c, any_r = true, true
  end
  ImGui.EndGroup(ctx)

  -- Colonne de droite : lanes, graphe, Trend, aide.
  ImGui.SameLine(ctx, 0, PANEL_GAP)
  ImGui.BeginGroup(ctx)
  local right_w = math.max(160, avail_w - left_w - PANEL_GAP)
  if env_lane_bar(ctx, right_w) then any_c, any_r = true, true end
  local canvas_h = math.max(60, avail_h - 3 * frame_h - pattern_module_height(ctx, 3) - 4 * SPACING)
  c, r = env_canvas(ctx, right_w, canvas_h)
  any_c, any_r = any_c or c, any_r or r
  c, r = env_pattern_module(ctx, right_w, enabled)
  any_c, any_r = any_c or c, any_r or r

  local label_w = ImGui.CalcTextSize(ctx, 'Trend') + SPACING
  ImGui.SetNextItemWidth(ctx, right_w - label_w)
  local tc, tr = ImGui.SliderDouble(ctx, 'Trend', params.trend * 1000, 20, 500, '%.0f ms')
  tip(ctx, 'How smooth the overall curve of the graph is (the line the Shape nodes sit on). Display only: it does not change the MIDI.')
  if tc then
    params.trend = tr / 1000
    if snap then render_env(snap, params, shapes, ranges, env_pattern()) end   -- la vue seule
  end
  if hint_row(ctx, 'env', right_w, ui.env_mode == 'range' and HINT_RANGE or HINT) then fit_env() end
  ImGui.EndGroup(ctx)

  -- La fenêtre volante du pattern rythmique.
  c, r = VPAT.window(ctx, VPAT.ENV)
  any_c, any_r = any_c or c, any_r or r

  if any_c and enabled then env_apply() end
  if any_r and enabled then commit_undo(snap.take, 'Edit MPE envelope points') end
end

----------------------------------------------------------------------------
-- Interface : Velocity
----------------------------------------------------------------------------

local vel_editor = {}

-- Fit to Display : la vue cadrée sur les vélocités, d'origine et calculées.
local function fit_vel()
  if not vsnap or #vsnap.notes == 0 then return end
  local hi = 0
  for _, note in ipairs(vsnap.notes) do
    hi = math.max(hi, note.vel, note.out or note.vel)
  end
  -- Du 0 (les tiges en partent) à la plus haute, avec une marge.
  set_view(shared_view, 0, math.min(1, hi / 127 * 1.08 + 0.01))
end

local function vel_canvas(ctx, w, h)
  ImGui.InvisibleButton(ctx, '##vel_canvas', w, h)
  local hovered = ImGui.IsItemHovered(ctx)
  local cx, cy = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)

  local has = vsnap and #vsnap.notes > 0
  local message = nil
  if not has then message = vsnap and 'Select notes to edit their velocity' or 'Open a MIDI editor' end
  -- Une marge de chaque côté pour la graduation 0 - 127.
  local label_w = ImGui.CalcTextSize(ctx, '127')
  local gutter = label_w + 18
  canvas_bg(ctx, dl, cx, cy, w, h, message)
  if not has then return false, false end

  local m = make_map(cx, cy, w, h, vsnap.t0, vsnap.t1, gutter, shared_view)
  view_input(ctx, shared_view, m, hovered)
  ImGui.DrawList_PushClipRect(dl, cx + 1, cy + 1, cx + w - 1, cy + h - 1, true)

  -- La grille et sa graduation, au pas que le zoom permet (32, 16, 8...),
  -- 127 en plus quand il est en vue.
  local values, step = grid_values(m, 127, { 32, 16, 8, 4, 2, 1 })
  local lines = {}
  for _, v in ipairs(values) do if v > 0 then lines[#lines + 1] = v end end
  draw_hlines(dl, m, lines)
  local labels = {}
  for _, v in ipairs(values) do labels[#labels + 1] = math.floor(v * 127 + 0.5) end
  if m.vhi >= 1 - 1e-9 and (labels[#labels] or 0) < 127 - step * 0.4 then labels[#labels + 1] = 127 end
  for _, n in ipairs(labels) do
    local s = tostring(n)
    local tw, th = ImGui.CalcTextSize(ctx, s)
    local y = m.vy(n / 127) - th * 0.5
    ImGui.DrawList_AddText(dl, cx + gutter - 8 - tw, y, P.faint, s)      -- à gauche, calé à droite
    ImGui.DrawList_AddText(dl, cx + w - gutter + 8, y, P.faint, s)       -- à droite, calé à gauche
  end

  -- La grille des mesures : mesure, groupe, temps (si assez de place).
  local beats = #vsnap.grid
  local show_beats = beats > 0 and m.iw / beats >= 6
  for _, g in ipairs(vsnap.grid) do
    if g.t >= m.t0 - 1e-6 and g.t <= m.t1 + 1e-6 and (g.level > 0 or show_beats) then
      local x = m.tx(g.t)
      local col = g.level == 2 and P.stroke_strong or (g.level == 1 and with_alpha(P.stroke_strong, 0x90) or P.stroke)
      ImGui.DrawList_AddLine(dl, x, cy + PAD_Y * 0.5, x, cy + h - PAD_Y * 0.5, col, g.level == 2 and 1.5 or 1.0)
    end
  end

  local function base_at() return vsnap.base or 0.5 end

  -- LES BÂTONNETS À LA MAIN (designer, 2026-11-17) : on attrape la tête
  -- d'une tige et on la glisse ; en balayant de côté, on dessine au crayon
  -- sur les notes traversées. La retouche est un écart (note.hand) ajouté
  -- en dernier au calcul : Offset, pattern, forme... la portent avec eux.
  -- Clic droit sur une tête : retire la retouche. Un nœud de la forme passe
  -- avant une tête ; une tête avant la ligne de la forme.
  local S = vel_editor
  local mx, my = ImGui.GetMousePos(ctx)
  local stem_hover = nil
  local stem_c, stem_r = false, false
  if hovered and not S.drag and not S.stem then
    local on_node = false
    for _, nd in ipairs(vnodes) do
      local dx, dy = mx - m.tx(nd.t), my - m.vy(clamp(base_at() + nd.d, 0, 1))
      if dx * dx + dy * dy <= NODE_HIT * NODE_HIT then on_node = true end
    end
    if not on_node then
      local best = 7 * 7
      for k, note in ipairs(vsnap.notes) do
        local dx, dy = mx - m.tx(note.time), my - m.vy((note.out or note.vel) / 127)
        if dx * dx + dy * dy <= best then best, stem_hover = dx * dx + dy * dy, k end
      end
    end
  end
  local function set_stem(note, y)
    local target = clamp(math.floor(m.yv(y) * 127 + 0.5), 1, 127)
    local hand = target - (note.auto or note.vel)
    if hand ~= (note.hand or 0) then
      note.hand = hand ~= 0 and hand or nil
      note.out = target                     -- tout de suite, pour le geste
      stem_c = true
    end
  end
  if stem_hover and ImGui.IsMouseClicked(ctx, 1) then
    if vsnap.notes[stem_hover].hand then vsnap.notes[stem_hover].hand = nil; stem_c, stem_r = true, true end
  elseif stem_hover and ImGui.IsMouseClicked(ctx, 0) and not ImGui.IsMouseDoubleClicked(ctx, 0) then
    local note = vsnap.notes[stem_hover]
    S.stem = { k = stem_hover, x0 = m.tx(note.time), px = mx, py = my, sweeping = false, moved = false }
  end
  if S.stem then
    local st = S.stem
    if ImGui.IsMouseDown(ctx, 0) then
      local resize_ns = sym('MouseCursor_ResizeNS')
      if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
      -- Avant de quitter la tige de côté : seule la note attrapée suit (les
      -- autres notes d'un accord gardent la leur). Ensuite : le crayon.
      if not st.sweeping and math.abs(mx - st.x0) > 4 then st.sweeping = true end
      if st.sweeping then
        local a, b = math.min(st.px, mx), math.max(st.px, mx)
        for _, note in ipairs(vsnap.notes) do
          local x = m.tx(note.time)
          if x >= a - 0.5 and x <= b + 0.5 then
            local t = b - a > 0.5 and (x - st.px) / (mx - st.px) or 1
            set_stem(note, st.py + (my - st.py) * clamp(t, 0, 1))
          end
        end
      else
        set_stem(vsnap.notes[st.k], my)
      end
      st.px, st.py = mx, my
      st.moved = st.moved or stem_c
    else
      stem_r = st.moved
      S.stem = nil
    end
  end
  if stem_hover and not S.stem then
    local resize_ns = sym('MouseCursor_ResizeNS')
    if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
  end

  local changed, released, hover_idx = node_editor(ctx, vel_editor, vnodes, m, base_at,
                                                   hovered and not stem_hover and not S.stem)
  changed, released = changed or stem_c, released or stem_r

  -- La ligne du 0, d'où partent les tiges : le bas du panneau n'est pas le 0.
  local y0 = m.vy(0)
  ImGui.DrawList_AddLine(dl, cx + gutter, y0, cx + w - gutter, y0, P.muted, 1.5)

  -- Les notes : une tige jusqu'à la vélocité, la vélocité d'origine en
  -- fantôme ; une retouche à la main cerclée.
  local grabbed = S.stem and S.stem.k
  for k, note in ipairs(vsnap.notes) do
    local x = m.tx(note.time)
    local out = note.out or note.vel
    local col = channel_colour(note.chan)
    if out ~= note.vel then
      ImGui.DrawList_AddCircle(dl, x, m.vy(note.vel / 127), 2.5, with_alpha(P.muted, 0x90), 0, 1.0)
    end
    ImGui.DrawList_AddLine(dl, x, y0, x, m.vy(out / 127), with_alpha(col, 0x60), 2.0)
    local lit = k == stem_hover or k == grabbed
    ImGui.DrawList_AddCircleFilled(dl, x, m.vy(out / 127), lit and 4.0 or 2.6, col)
    if note.hand then ImGui.DrawList_AddCircle(dl, x, m.vy(out / 127), 4.5, P.text, 0, 1.0) end
  end
  if stem_hover or grabbed then
    local note = vsnap.notes[stem_hover or grabbed]
    local s = tostring(note.out or note.vel)
    local tw, th = ImGui.CalcTextSize(ctx, s)
    local x, y = m.tx(note.time) - tw * 0.5, m.vy((note.out or note.vel) / 127) - th - 8
    ImGui.DrawList_AddRectFilled(dl, x - 3, y - 1, x + tw + 3, y + th + 1, with_alpha(P.bg, 0xE0))
    ImGui.DrawList_AddText(dl, x, y, P.text, s)
  end

  draw_shape(dl, m, vnodes, base_at, hover_idx)
  ImGui.DrawList_PopClipRect(dl)
  return changed, released
end

local function vel_status()
  if not vsnap then return 'Open a MIDI editor' end
  local n = #vsnap.notes
  if n == 0 then return 'Select notes' end
  return string.format('%d note%s  ·  %s', n, n > 1 and 's' or '', vsnap.sig or '')
end

-- LE MODULE PATTERN : des accents tirés de la signature rythmique, et une
-- variation. Un cadre à lui, titré, pour qu'on voie ce qui va ensemble :
--   [Downbeat|Backbeat|Offbeat|Flat]  [Amount ............]
--   [Low ...... | High ......]  [Vary ........]  [Reroll]
local function pattern_module(ctx, w, enabled)
  local any_c, any_r = false, false
  local nc, nv = push_lists(ctx,
    { { 'Col_ChildBg', P.surface }, { 'Col_Border', P.stroke } },
    { { 'StyleVar_WindowPadding', { PATTERN_PAD_X, PATTERN_PAD_Y } }, { 'StyleVar_ChildBorderSize', { 1.0 } } })
  local child_flags = (sym('ChildFlags_Borders') or sym('ChildFlags_Border') or 0)
                    | (sym('ChildFlags_AlwaysUseWindowPadding') or 0)
  local window_flags = ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse
  local visible = ImGui.BeginChild(ctx, '##pattern', w, pattern_module_height(ctx), child_flags, window_flags)
  if visible then
    local inner_w = ImGui.GetContentRegionAvail(ctx)
    local x0 = ImGui.GetCursorPosX(ctx)

    -- Titre : ce que fait le module.
    text_coloured(ctx, P.text, 'Pattern')
    ImGui.SameLine(ctx, 0, 10)
    local sig = vsnap and vsnap.sig
    text_coloured(ctx, P.faint, 'Accents from the time signature' .. (sig and ('  ·  ' .. sig) or ''))

    -- Ligne 1 : le style, et combien il s'applique.
    for i, style in ipairs(STYLES) do
      if i > 1 then ImGui.SameLine(ctx, 0, 4) end
      local pressed = solid_button(ctx, style.name .. (style.custom and '...' or '') .. '##style', 0, 0,
                                   vparams.style == i)
      tip(ctx, style.tip)
      if pressed and style.custom then
        -- Custom : le choisir ouvre sa fenêtre ; déjà choisi, l'ouvre / la ferme.
        VPAT.ui.open = vparams.style ~= i or not VPAT.ui.open
        if VPAT.ui.open then
          local mx, my = ImGui.GetMousePos(ctx)
          ImGui.SetNextWindowPos(ctx, mx + 20, my - 520, sym('Cond_FirstUseEver') or 0)
        end
      end
      if pressed and vparams.style ~= i then
        vparams.style, any_c, any_r = i, true, true
      end
    end
    ImGui.SameLine(ctx, 0, SPACING)
    local c, r, v = named_slider(ctx, '##pattern_amount', math.max(60, x0 + inner_w - ImGui.GetCursorPosX(ctx)),
                                 vparams.pattern * 100, 0, 100, 'Amount %.0f %%', 0)
    tip(ctx, 'How much the velocities move toward the pattern: 0 % keeps them, 100 % is the pattern itself.\nDouble-click: 0.')
    if c then vparams.pattern, any_c = v / 100, true end
    any_r = any_r or r

    -- Ligne 2 : la plage des accents, la variation et son tirage.
    local reroll_w = ImGui.CalcTextSize(ctx, 'Reroll') + 20
    local rest = inner_w - reroll_w - 2 * SPACING
    local range_w = math.floor(rest * 0.55)
    ImGui.SetNextItemWidth(ctx, range_w)
    local rc, lo, hi = ImGui.DragIntRange2(ctx, '##velrange', vparams.low, vparams.high, 0.5, 1, 127,
                                           'Low %d', 'High %d')
    tip(ctx, 'The velocity of the weakest (Low) and strongest (High) positions of the pattern. Drag, or Ctrl+click to type.')
    if rc then
      vparams.low, vparams.high = clamp(lo, 1, 127), clamp(hi, 1, 127)
      any_c = true
    end
    if ImGui.IsItemDeactivatedAfterEdit(ctx) then any_r = true end
    ImGui.SameLine(ctx, 0, SPACING)
    c, r, v = named_slider(ctx, '##vary', math.max(60, x0 + inner_w - reroll_w - SPACING - ImGui.GetCursorPosX(ctx)),
                           vparams.variation * MAX_VARY, 0, MAX_VARY, 'Vary ± %.0f', 0)
    tip(ctx, 'Random variation added to each note, up to this much. Each note keeps its draw until Reroll.\nDouble-click: 0.')
    if c then vparams.variation, any_c = v / MAX_VARY, true end
    any_r = any_r or r
    ImGui.SameLine(ctx, 0, SPACING)
    ImGui.SetCursorPosX(ctx, x0 + inner_w - reroll_w)
    local reroll = solid_button(ctx, 'Reroll', reroll_w, 0)
    tip(ctx, 'A new random draw for Vary.')
    if reroll then
      vparams.seed = (vparams.seed % 9973) + 1
      any_c, any_r = true, true
    end
  end
  ImGui.EndChild(ctx)
  pop_lists(ctx, nc, nv)
  return any_c and enabled, any_r and enabled
end

local function vel_tab(ctx, avail_w, avail_h)
  local enabled = vsnap ~= nil and #vsnap.notes > 0
  local frame_h = ImGui.GetFrameHeight(ctx)
  local line_h = ImGui.GetTextLineHeight(ctx)
  local left_w = faders_width(VEL_FADERS)
  local any_c, any_r = false, false

  -- Colonne de gauche : l'édition globale (Offset, Spread), Reset.
  ImGui.BeginGroup(ctx)
  local fader_h = math.max(60, avail_h - 2 * line_h - frame_h - 3 * SPACING)
  local c, r = fader_row(ctx, VEL_FADERS, vparams, enabled, fader_h)
  any_c, any_r = any_c or c, any_r or r
  local half = math.floor((left_w - 4) / 2)
  local reset = solid_button(ctx, 'Reset##vel', half, 0)
  tip(ctx, 'Back to the captured velocities: Offset, Spread, pattern, variation and shape to neutral.')
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, 'Commit##vel', left_w - half - 4, 0) and enabled then commit('vel') end
  tip(ctx, 'Keep the result as the new starting point: the controls go back to neutral, and the next edits apply on top of it. The undo history keeps every step.')
  if reset then
    for k, v in pairs(VP_NEUTRAL) do vparams[k] = v end
    for _, node in ipairs(vnodes) do node.d = 0 end
    if vsnap then for _, note in ipairs(vsnap.notes) do note.hand = nil end end
    any_c, any_r = true, true
  end
  ImGui.EndGroup(ctx)

  -- Colonne de droite : graphe, son aide, puis le module Pattern.
  ImGui.SameLine(ctx, 0, PANEL_GAP)
  ImGui.BeginGroup(ctx)
  local right_w = math.max(160, avail_w - left_w - PANEL_GAP)
  local canvas_h = math.max(60, avail_h - frame_h - pattern_module_height(ctx) - 2 * SPACING)
  c, r = vel_canvas(ctx, right_w, canvas_h)
  any_c, any_r = any_c or c, any_r or r
  if hint_row(ctx, 'vel', right_w, 'Drag a stem: its velocity (sideways: draw)  ·  Right-click a stem: undo it  ·  '
                                   .. 'Shape: drag a node or the line, double-click add, right-click delete') then fit_vel() end

  c, r = pattern_module(ctx, right_w, enabled)
  any_c, any_r = any_c or c, any_r or r
  ImGui.EndGroup(ctx)

  -- La fenêtre volante du pattern Custom (définie avec le Pattern : elle
  -- reprend ses cercles).
  c, r = VPAT.window(ctx, VPAT.VEL)
  any_c, any_r = any_c or c, any_r or r

  if any_c and enabled then vel_apply() end
  if any_r and enabled then commit_undo(vsnap.take, 'Edit note velocities') end
end

----------------------------------------------------------------------------
-- Interface : fenêtre
----------------------------------------------------------------------------

----------------------------------------------------------------------------
-- Interface : Pattern
----------------------------------------------------------------------------

-- Une fermeture, pour la même raison que le zoom : seuls pat_tab et
-- pat_status sortent.
local pat_tab, pat_status, pat_undo = (function()

local PAT_LEFT_W = 230
local RHYTHM_H = 44
-- Ce que le graphe édite : la courbe, ou ses limites (plancher / plafond).
local pat_edit = 'curve'
local pat_range_state = {}
local PAT_EDIT_MODES = {
  { key = 'curve', label = 'Curve',
    tip = 'Draw the movement.' },
  { key = 'limits', label = 'Limits',
    tip = 'Draw a floor and a ceiling for the movement: the register it may use, over time.\nNear a limit, drag: freehand  ·  Shift: straight line  ·  Ctrl: horizontal  ·  Alt: move the whole limit.\nBetween the limits, drag: move both together  ·  Double-click: reset.' },
}
local PAT_RANGE_OPS = {
  { key = 'scale', label = 'Rescale',
    tip = 'Squash or expand: the whole curve is remapped between the floor and the ceiling.' },
  { key = 'clamp', label = 'Clip',
    tip = 'Only the parts of the curve beyond a limit are pulled back onto it. The rest does not move.' },
}

-- Une liste déroulante : { label, tip } ; retourne changed, index.
local function combo(ctx, id, items, idx, w)
  ImGui.SetNextItemWidth(ctx, w)
  local changed = false
  if ImGui.BeginCombo(ctx, id, items[idx].label) then
    for i, it in ipairs(items) do
      if ImGui.Selectable(ctx, it.label .. '##' .. id .. i, i == idx) then idx, changed = i, true end
      tip(ctx, it.tip)
    end
    ImGui.EndCombo(ctx)
  end
  return changed, idx
end

local function next_pattern_name()
  local used = {}
  for _, p in ipairs(pat.patterns) do used[p.name:upper()] = true end
  for c = string.byte('A'), string.byte('Z') do
    if not used[string.char(c)] then return string.char(c) end
  end
  return 'P' .. (#pat.patterns + 1)
end

local function copy_pattern(p, name)
  local np = new_pattern(name)
  np.bars, np.grid, np.range = p.bars, p.grid, p.range
  for _, r in ipairs(p.rhythm) do np.rhythm[#np.rhythm + 1] = { step = r.step, len = r.len } end
  np.motion = copy_pts(p.motion)
  np.cycles = p.cycles or 1
  local R = p.limits or PAT_POLISH.default_limits()
  np.limits = PAT_POLISH.default_limits(R.op)
  np.limits.floor, np.limits.ceil = copy_pts(R.floor), copy_pts(R.ceil)
  if p.gen then
    np.gen = { cycle = p.gen.cycle, legato = p.gen.legato, qlen = p.gen.qlen, circles = {} }
    for i, c in ipairs(p.gen.circles) do np.gen.circles[i] = { pulses = c.pulses, steps = c.steps, rot = c.rot } end
  end
  return np
end

-- Le pool du début de la sélection (sa première mesure, ou son bloc) : les
-- lignes que montre le graphe du mouvement.
-- LA FENÊTRE D'APERÇU (designer, 2026-11-21) : la première qui a un vrai
-- pool (deux notes ou plus) -- une levée seule (une note avant la première
-- mesure pleine) ne réduit plus le graphe à une ligne. Retourne son début,
-- sa fin et son échelle.
local function preview_window(p)
  if not psnap or not psnap.qn0 then return nil end
  local q = psnap.qn0
  local first_q, first_we, first_lad
  for _ = 1, 64 do
    local we = window_end(psnap, q, p.bars)
    local lad = ladder_at(psnap, q, we, q, pat.harmony)
    if not first_q then first_q, first_we, first_lad = q, we, lad end
    if #lad >= 2 then return q, we, lad end
    if we <= q + 1e-9 or we >= psnap.qn_end - 1e-9 then break end
    q = we
  end
  return first_q, first_we, first_lad
end

local function first_ladder(p)
  local _, _, lad = preview_window(p)
  return lad or {}
end

-- La marge des deux côtés des graphes du pattern (les noms de notes), la
-- même pour le mouvement et le rythme, pour que leurs pas tombent ensemble.
local function pat_gutter(ctx) return ImGui.CalcTextSize(ctx, 'C#-1') + 18 end

-- La courbe de p au temps t du pattern : son cycle, répété ×p.cycles.
local function pat_motion_at(p, t)
  local N = math.max(1, p.cycles or 1)
  local u = t * N
  local k = math.floor(u)
  return poly_at(p.motion, k >= N and 1 or u - k)
end

-- La force d'une position du pattern (en noires depuis le début de la
-- fenêtre, qui commence sur une barre), selon la signature de la
-- sélection : 4 la mesure, 3 un groupe (6/8 : la 2e noire pointée ; 4/4 :
-- le 3e temps), 2 un temps, 1 sa moitié, 0 plus fin.
local function pat_grid_level(qn)
  local num = psnap and tonumber(psnap.num) or 4
  local denom = psnap and tonumber(psnap.denom) or 4
  -- Exact (pas la tolérance de jeu live du Velocity) : les pas sont sur la grille.
  local function on(x, unit) local r = x / unit; return math.abs(r - math.floor(r + 0.5)) < 1e-6 end
  local u = (qn * denom / 4) % num
  if on(u, num) then return 4 end
  local groups, compound = groups_of(num, denom)
  local c = 0
  for i = 1, #groups - 1 do
    c = c + groups[i]
    if math.abs(u - c) < 1e-6 then return 3 end
  end
  -- Composé (6/8, 12/8) : les croches sont les temps écrits.
  if on(u, 1) then return 2 end
  if on(u, 0.5) then return 1 end
  return 0
end

-- LE MOUVEMENT : dessiner la courbe, comme une limite de l'onglet Envelopes.
-- Glisser : à main levée ; Shift : une droite depuis le clic ; Ctrl : à
-- plat ; Shift + Alt : toute la courbe d'un bloc ; double-clic : à plat, à
-- cette hauteur.
-- ALT : LES POINTS, comme une enveloppe (designer, 2026-11-21). Alt + clic
-- pose un point (ou attrape celui sous la souris) ; glisser ne déplace que
-- CE point, des droites vers ses voisins ; les points qu'il survole en
-- glissant s'effacent (et reviennent s'il repasse). Alt + clic droit : le
-- retire. grid_snap(t, v), s'il est donné, aimante le point au grid (pas
-- du rythme, lignes du pool). Retourne changed, released, actif.
local POINT_HIT = 7
local motion_state = {}
local function motion_editor(ctx, p, m0, hovered, grid_snap0)
  local mx, my = ImGui.GetMousePos(ctx)
  -- ×N : on édite LE cycle, dans la répétition sous la souris (gardée le
  -- temps d'un geste) ; les autres répétitions suivent. `m` et `grid_snap`
  -- parlent en temps du cycle (0..1).
  local N = math.max(1, p.cycles or 1)
  local held = motion_state.draw and motion_state.draw.p == p and motion_state.draw.k
  local k = held or clamp(math.floor(m0.xt(mx) * N), 0, N - 1)
  local m = { t0 = 0, t1 = 1, vy = m0.vy, yv = m0.yv,
              tx = function(u) return m0.tx((k + u) / N) end,
              xt = function(x) return m0.xt(x) * N - k end }
  local grid_snap = grid_snap0 and function(u, vv)
    local tt, sv = grid_snap0(clamp((k + u) / N, 0, 1), vv)
    return clamp(tt * N - k, 0, 1), sv
  end
  local t = clamp(m.xt(mx), 0, 1)
  local v = clamp(m.yv(my), 0, 1)
  if grid_snap then t, v = grid_snap(t, v) end
  local changed, released = false, false
  local mods = ImGui.GetKeyMods(ctx)
  local alt = (mods & ImGui.Mod_Alt) ~= 0
  local shift = (mods & ImGui.Mod_Shift) ~= 0

  -- Le point sous la souris (pour Alt), le plus proche.
  local function point_near()
    local best, bi = POINT_HIT * POINT_HIT, nil
    for i, pt in ipairs(p.motion) do
      local dx, dy = mx - m.tx(pt.t), my - m.vy(clamp(pt.v, 0, 1))
      if dx * dx + dy * dy <= best then best, bi = dx * dx + dy * dy, i end
    end
    return bi
  end
  -- LA SÉLECTION (designer, 2026-11-21) : clic droit + glisser trace un
  -- rectangle, les points dedans sont choisis (Shift : en plus) ; glisser
  -- l'un d'eux les déplace tous ; Delete les retire. Un ensemble de
  -- références aux points de p.motion : une courbe redessinée (nouveaux
  -- points) la vide d'elle-même.
  motion_state.sel = motion_state.sel or {}
  local sel = motion_state.sel
  local function has_sel()
    for _, pt in ipairs(p.motion) do if sel[pt] then return true end end
    return false
  end
  local near_i = point_near()
  local on_sel = near_i and sel[p.motion[near_i]]
  motion_state.hover_i = (hovered and ((alt and not shift) or on_sel) and not motion_state.draw) and near_i or nil

  -- Delete : les points choisis s'en vont (pas les deux bouts).
  if hovered and has_sel() and ImGui.IsKeyPressed(ctx, ImGui.Key_Delete, false) then
    for j = #p.motion - 1, 2, -1 do
      if sel[p.motion[j]] then table.remove(p.motion, j) end
    end
    motion_state.sel = {}
    changed, released = true, true
  end

  -- Le rectangle de sélection.
  local box = motion_state.box
  if box and box.p == p then
    if ImGui.IsMouseDown(ctx, 1) then
      box.x1, box.y1 = mx, my
    else
      local new_sel = box.add and sel or {}
      if math.abs(mx - box.x0) + math.abs(my - box.y0) > 3 then
        local xa, xb = math.min(box.x0, mx), math.max(box.x0, mx)
        local ya, yb = math.min(box.y0, my), math.max(box.y0, my)
        -- Un point est pris si l'une de ses répétitions est dans le rectangle.
        for _, pt in ipairs(p.motion) do
          local y = m.vy(clamp(pt.v, 0, 1))
          for kk = 0, N - 1 do
            local x = m0.tx((kk + pt.t) / N)
            if x >= xa and x <= xb and y >= ya and y <= yb then new_sel[pt] = true end
          end
        end
      end
      motion_state.sel, sel, motion_state.box = new_sel, new_sel, nil
    end
  elseif box then
    motion_state.box = nil
  end

  if hovered and alt and not shift and ImGui.IsMouseClicked(ctx, 1) then
    -- Alt + clic droit : retirer un point (pas les deux bouts).
    local i = point_near()
    if i and i > 1 and i < #p.motion then
      table.remove(p.motion, i)
      changed, released = true, true
    end
  elseif hovered and not alt and ImGui.IsMouseClicked(ctx, 1) then
    motion_state.box = { p = p, x0 = mx, y0 = my, x1 = mx, y1 = my, add = shift }
  elseif hovered and ImGui.IsMouseDoubleClicked(ctx, 0) and not alt and not on_sel then
    motion_state.draw = nil
    p.motion = { { t = 0, v = v }, { t = 1, v = v } }
    changed, released = true, true
  elseif hovered and ImGui.IsMouseClicked(ctx, 0) and on_sel and not (alt and shift) then
    -- Glisser un point choisi : tout le groupe suit.
    local d = { p = p, k = k, group = true, cx = mx, cy = my, sel = {}, rest = {},
                at = p.motion[near_i].t, av = p.motion[near_i].v, lo = 1, hi = 0 }
    for j, pt in ipairs(p.motion) do
      local c = { t = pt.t, v = pt.v }
      if sel[pt] then
        d.sel[#d.sel + 1] = c
        d.lo, d.hi = math.min(d.lo, pt.t), math.max(d.hi, pt.t)
        if j == 1 or j == #p.motion then d.edge = true end
      else
        d.rest[#d.rest + 1] = c
      end
    end
    motion_state.draw = d
  elseif hovered and ImGui.IsMouseClicked(ctx, 0) then
    -- Un clic ailleurs : la sélection tombe.
    motion_state.sel, sel = {}, {}
    local move = alt and shift
    if alt and not move then
      -- Un point : celui sous la souris, ou un nouveau.
      local i = point_near()
      -- Un point neuf tout au bord : c'est le bout de la courbe qu'on prend,
      -- posé tout de suite à la hauteur du clic.
      local at_edge = false
      if not i and t < 1e-9 then i, at_edge = 1, true
      elseif not i and t > 1 - 1e-9 then i, at_edge = #p.motion, true end
      local d = { p = p, k = k, point = true, cx = mx, cy = my, new = at_edge or nil }
      if i then
        local pt = p.motion[i]
        d.t0, d.v0 = pt.t, pt.v
        if i == 1 or i == #p.motion then d.fixed_t = pt.t end
        d.backup = copy_pts(p.motion)
        table.remove(d.backup, i)
      else
        d.t0, d.v0, d.backup = t, v, copy_pts(p.motion)
        d.new = true
      end
      motion_state.draw = d
    else
      motion_state.draw = { p = p, k = k, straight = shift and not move, move = move,
                            at = t, av = v, lt = t, lv = v, sv = m.yv(my), backup = copy_pts(p.motion) }
      if not move then
        put_segment(p.motion, t, v, t, v)
        changed = true
      end
    end
  end

  local d = motion_state.draw
  if d and d.p == p and d.group then
    if ImGui.IsMouseDown(ctx, 0) then
      if d.moved or math.abs(mx - d.cx) + math.abs(my - d.cy) > 2 then
        d.moved = true
        -- Le point attrapé mène (aimanté s'il le faut), les autres suivent.
        local nt = clamp(d.at + m.xt(mx) - m.xt(d.cx), 0, 1)
        local nv = clamp(d.av + m.yv(my) - m.yv(d.cy), 0, 1)
        if grid_snap then nt, nv = grid_snap(nt, nv) end
        local dt, dv = nt - d.at, nv - d.av
        -- Un bout de la courbe dans le groupe : on ne bouge qu'en hauteur.
        if d.edge then dt = 0 else dt = clamp(dt, 1e-6 - d.lo, 1 - 1e-6 - d.hi) end
        if dt ~= d.dt or dv ~= d.dv then
          local pts, new_sel = {}, {}
          for _, r in ipairs(d.rest) do
            local edge = r.t < 1e-9 or r.t > 1 - 1e-9
            -- Les points que le groupe survole en dehors de son étendue s'effacent.
            local swept = (dt < 0 and r.t >= d.lo + dt - 1e-9 and r.t < d.lo)
                       or (dt > 0 and r.t > d.hi and r.t <= d.hi + dt + 1e-9)
            if edge or not swept then pts[#pts + 1] = { t = r.t, v = r.v } end
          end
          for _, s in ipairs(d.sel) do
            local np = { t = s.t + dt, v = clamp(s.v + dv, 0, 1) }
            pts[#pts + 1] = np
            new_sel[np] = true
          end
          table.sort(pts, function(a, b) return a.t < b.t end)
          p.motion, motion_state.sel, d.dt, d.dv, changed = pts, new_sel, dt, dv, true
        end
      end
    else
      released = d.moved or false
      motion_state.draw = nil
    end
  elseif d and d.p == p and d.point then
    if ImGui.IsMouseDown(ctx, 0) then
      -- Un point attrapé ne bouge qu'une fois la souris partie (pas de saut
      -- au clic) ; un point nouveau est posé tout de suite.
      if d.new or d.dragging or math.abs(mx - d.cx) + math.abs(my - d.cy) > 2 then
        d.dragging = true
        -- Amené tout au bord, le point REMPLACE le bout de la courbe (qui
        -- revient s'il repart vers l'intérieur) -- sinon il resterait collé
        -- contre lui, et la courbe tomberait à la verticale au bord.
        local nt = d.fixed_t or clamp(t, 0, 1)
        if nt ~= d.lt or v ~= d.lv then
          local lo, hi = math.min(d.t0, nt), math.max(d.t0, nt)
          local pts = copy_pts(d.backup)
          for k = #pts, 1, -1 do
            local pt = pts[k]
            local edge = pt.t < 1e-9 or pt.t > 1 - 1e-9
            if edge then
              if math.abs(pt.t - nt) < 1e-9 then table.remove(pts, k) end
            elseif pt.t >= lo - 1e-9 and pt.t <= hi + 1e-9 then
              table.remove(pts, k)
            end
          end
          pts[#pts + 1] = { t = nt, v = v }
          table.sort(pts, function(a, b) return a.t < b.t end)
          p.motion, d.lt, d.lv, changed = pts, nt, v, true
        end
      end
    else
      released = d.dragging or false
      motion_state.draw = nil
    end
  elseif d and d.p == p then
    if ImGui.IsMouseDown(ctx, 0) then
      if d.move then
        local resize_ns = sym('MouseCursor_ResizeNS')
        if resize_ns then ImGui.SetMouseCursor(ctx, resize_ns) end
        local delta = m.yv(my) - d.sv
        if grid_snap then
          -- Aimanté : la courbe monte / descend d'une ligne du pool à la fois.
          local _, sv0 = grid_snap(0, d.sv)
          local _, sv1 = grid_snap(0, clamp(m.yv(my), 0, 1))
          delta = sv1 - sv0
        end
        if delta ~= d.delta then
          local pts = copy_pts(d.backup)
          for _, pt in ipairs(pts) do pt.v = clamp(pt.v + delta, 0, 1) end
          p.motion, d.delta, changed = pts, delta, true
        end
      else
        local mods = ImGui.GetKeyMods(ctx)
        local ctrl = (mods & ImGui.Mod_Ctrl) ~= 0
        -- Shift pressé en glissant : la droite part du point atteint ;
        -- relâché : le dessin libre reprend de là.
        local str = shift
        if str and not d.straight and not d.hlock then
          d.straight, d.at, d.av, d.backup = true, d.lt, d.lv, copy_pts(p.motion)
        elseif not str and d.straight then
          d.straight = false
        end
        if ctrl and not d.hlock then
          d.hlock = { t = d.lt, v = d.lv, backup = copy_pts(p.motion) }
        elseif not ctrl and d.hlock then
          d.at, d.av, d.backup, d.hlock = d.lt, d.lv, copy_pts(p.motion), nil
        end
        if d.hlock then
          if t ~= d.lt then
            local pts = copy_pts(d.hlock.backup)
            put_segment(pts, d.hlock.t, d.hlock.v, t, d.hlock.v)
            p.motion, d.lt, d.lv, changed = pts, t, d.hlock.v, true
          end
        elseif t ~= d.lt or v ~= d.lv then
          if d.straight then
            local pts = copy_pts(d.backup)
            put_segment(pts, d.at, d.av, t, v)
            p.motion = pts
          else
            put_segment(p.motion, d.lt, d.lv, t, v)
          end
          d.lt, d.lv, changed = t, v, true
        end
      end
    else
      released = true
      motion_state.draw = nil
    end
  elseif d then
    motion_state.draw = nil
  end
  return changed, released, motion_state.draw ~= nil
end

-- Le graphe du mouvement : l'échelle de la première fenêtre en lignes (ses
-- notes nommées des deux côtés, les fondamentales marquées), les pas du
-- rythme en repères, la courbe, et la note que chaque pas jouera.
local function motion_canvas(ctx, p, w, h)
  ImGui.InvisibleButton(ctx, '##motion', w, h)
  local hovered = ImGui.IsItemHovered(ctx)
  local cx, cy = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  canvas_bg(ctx, dl, cx, cy, w, h, nil)

  local gutter = pat_gutter(ctx)
  local m = make_map(cx, cy, w, h, 0, 1, gutter)
  local ladder = first_ladder(p)
  local L = #ladder
  local function rung_v(i) return L > 1 and (i - 1) / (L - 1) or 0 end

  if L > 0 then
    local _, th = ImGui.CalcTextSize(ctx, 'C')
    local gap = L > 1 and m.ih / (L - 1) or m.ih
    local every = math.max(1, math.ceil(th * 1.1 / math.max(gap, 1)))
    local root_pc = ladder[1].pitch % 12
    for i, r in ipairs(ladder) do
      local y = m.vy(rung_v(i))
      local is_root = r.pitch % 12 == root_pc
      ImGui.DrawList_AddLine(dl, m.cx + gutter, y, m.cx + w - gutter, y,
                             is_root and P.stroke_strong or P.stroke, 1.0)
      if (i - 1) % every == 0 or i == L then
        local s = note_name(r.pitch)
        local tw = ImGui.CalcTextSize(ctx, s)
        local col = is_root and P.muted or P.faint
        ImGui.DrawList_AddText(dl, cx + gutter - 8 - tw, y - th * 0.5, col, s)
        ImGui.DrawList_AddText(dl, cx + w - gutter + 8, y - th * 0.5, col, s)
      end
    end
  else
    local s = 'Select chords or a melody: their notes become the ladder the curve moves on'
    local tw, th = ImGui.CalcTextSize(ctx, s)
    ImGui.DrawList_AddText(dl, cx + (w - tw) * 0.5, cy + 12, P.faint, s)
  end

  local steps = pattern_steps(p, psnap)

  -- Snap : en temps sur les pas du rythme, en hauteur sur les lignes du pool.
  local grid_snap = nil
  if pat.snap then
    grid_snap = function(t, v)
      if steps > 0 then t = math.floor(t * steps + 0.5) / steps end
      if L > 1 then v = math.floor(v * (L - 1) + 0.5) / (L - 1) end
      return t, v
    end
  end

  -- LE GRID (designer, 2026-11-21) : les pas, marqués selon la signature
  -- de la sélection -- la mesure, ses groupes (6/8 : deux temps de noire
  -- pointée ; 7/8 : 2+2+3...), les temps, puis les subdivisions.
  local step_qn0 = PAT_GRIDS[p.grid].qn
  local step_px0 = m.iw / math.max(1, steps)
  for s = 0, steps do
    local lv = pat_grid_level(s * step_qn0)
    local col, thick
    if lv >= 4 then col, thick = with_alpha(P.muted, 0xB0), 1.5
    elseif lv == 3 then col, thick = with_alpha(P.muted, 0x70), 1.0
    elseif lv == 2 then col, thick = P.stroke_strong, 1.0
    elseif lv == 1 and step_px0 >= 5 then col, thick = P.stroke, 1.0
    elseif step_px0 >= 9 then col, thick = with_alpha(P.stroke, 0x70), 1.0 end
    if col then
      local x = m.tx(s / steps)
      ImGui.DrawList_AddLine(dl, x, cy + PAD_Y * 0.5, x, cy + h - PAD_Y * 0.5, col, thick)
    end
  end
  -- ×N : la limite de chaque répétition de la courbe.
  local N = math.max(1, p.cycles or 1)
  for k = 1, N - 1 do
    local x = m.tx(k / N)
    ImGui.DrawList_AddLine(dl, x, cy + 2, x, cy + PAD_Y, with_alpha(P.accent, 0xA0), 2.0)
    ImGui.DrawList_AddLine(dl, x, cy + h - PAD_Y, x, cy + h - 2, with_alpha(P.accent, 0xA0), 2.0)
  end

  p.limits = p.limits or PAT_POLISH.default_limits()
  local R = p.limits
  local limits_mode = pat_edit == 'limits'
  local changed, released, active, near
  if limits_mode then
    changed, released, near = range_editor(ctx, pat_range_state, R, m, hovered, grid_snap)
    active = pat_range_state.draw ~= nil
  else
    changed, released, active = motion_editor(ctx, p, m, hovered, grid_snap)
  end
  draw_limits(dl, m, R, near, limits_mode)

  -- Snap : SEULEMENT PENDANT L'ÉDITION (designer, 2026-11-21) -- au repos
  -- la souris reste libre, pour viser et attraper n'importe quel point ;
  -- pendant un tracé (main levée, droite, limite), le curseur est caché et
  -- une croix montre où le trait tombe. Un point ou un groupe qu'on tire se
  -- montre lui-même, aimanté.
  local md0 = motion_state.draw
  local moving = (md0 and (md0.move or md0.group or md0.point))
              or (pat_range_state.draw and (pat_range_state.draw.move or pat_range_state.draw.both))
  if grid_snap and active and not moving then
    local mx, my = ImGui.GetMousePos(ctx)
    local st, sv = grid_snap(clamp(m.xt(mx), 0, 1), clamp(m.yv(my), 0, 1))
    local sx, sy = m.tx(st), m.vy(sv)
    local none = sym('MouseCursor_None')
    if none then ImGui.SetMouseCursor(ctx, none) end
    local arm = 7
    ImGui.DrawList_AddLine(dl, sx - arm, sy, sx + arm, sy, P.text, 1.5)
    ImGui.DrawList_AddLine(dl, sx, sy - arm, sx, sy + arm, P.text, 1.5)
    ImGui.DrawList_AddCircle(dl, sx, sy, 4.0, P.accent, 0, 1.5)
    -- Pendant une droite (Shift) : son point de départ, marqué.
    local d = motion_state.draw
    if d and d.straight and not limits_mode then
      ImGui.DrawList_AddCircleFilled(dl, m.tx(d.at), m.vy(clamp(d.av, 0, 1)), 3.5, P.text)
    end
  end

  -- Les pas du rythme, en repères verticaux.
  for _, r in ipairs(p.rhythm) do
    if r.step < steps then
      local x = m.tx(r.step / steps)
      ImGui.DrawList_AddLine(dl, x, cy + PAD_Y * 0.5, x, cy + h - PAD_Y * 0.5, with_alpha(P.accent, 0x30), 1.0)
    end
  end

  -- La courbe dessinée et, avec des limites, la courbe qui joue (passée
  -- par les limites). En mode Curve, celle qu'on dessine reste vive --
  -- sous la pointe de la souris -- et celle qui joue passe en discret ; en
  -- mode Limits, l'inverse.
  local col = ((active or hovered) and not limits_mode) and P.text or P.accent
  local flat = limits_are_flat(R)
  local raw_strong = flat or not limits_mode
  local raw_col = raw_strong and col or with_alpha(P.muted, 0x80)
  local played_col = limits_mode and col or with_alpha(P.accent, 0x70)
  if not flat then
    local n = math.max(2, math.floor(m.iw / 3))
    local px, py
    for i = 0, n do
      local t = i / n
      local x, y = m.tx(t), m.vy(PAT_POLISH.limit_v(R, t, clamp(pat_motion_at(p, t), 0, 1)))
      if px then ImGui.DrawList_AddLine(dl, px, py, x, y, played_col, limits_mode and 2.0 or 1.5) end
      px, py = x, y
    end
  end
  -- La courbe, dans chacune de ses N répétitions.
  local function ctx_x(k, u) return m.tx((k + u) / N) end
  for k = 0, N - 1 do
    for i = 1, #p.motion - 1 do
      local a, b = p.motion[i], p.motion[i + 1]
      ImGui.DrawList_AddLine(dl, ctx_x(k, a.t), m.vy(clamp(a.v, 0, 1)), ctx_x(k, b.t), m.vy(clamp(b.v, 0, 1)),
                             raw_col, raw_strong and 2.0 or 1.0)
    end
  end
  -- Alt : les points de la courbe, comme une enveloppe ; celui sous la
  -- souris (ou attrapé) en plus gros.
  -- Les points choisis (rectangle au clic droit) restent visibles, en blanc.
  local md = motion_state.draw
  local point_drag = md and md.p == p and (md.point or md.group)
  local alt_held = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Alt) ~= 0
  local box = motion_state.box
  box = box and box.p == p and box or nil
  local sel = motion_state.sel or {}
  if not limits_mode then
    local show_all = (hovered and alt_held) or point_drag or box
    local hi = motion_state.hover_i
    local bxa, bxb, bya, byb
    if box then
      bxa, bxb = math.min(box.x0, box.x1), math.max(box.x0, box.x1)
      bya, byb = math.min(box.y0, box.y1), math.max(box.y0, box.y1)
    end
    for i, pt in ipairs(p.motion) do
      local y = m.vy(clamp(pt.v, 0, 1))
      local in_box = false
      if box and y >= bya and y <= byb then
        for k = 0, N - 1 do
          local x = ctx_x(k, pt.t)
          if x >= bxa and x <= bxb then in_box = true end
        end
      end
      local chosen = sel[pt] or in_box
      if show_all or chosen then
        local big = i == hi or (md and md.point and md.dragging and math.abs(pt.t - (md.lt or -1)) < 1e-9)
        local r = big and 5.5 or (chosen and 4.0 or 3.0)
        -- Chaque répétition montre ses points ; on peut attraper dans n'importe laquelle.
        for k = 0, N - 1 do
          local x = ctx_x(k, pt.t)
          ImGui.DrawList_AddCircleFilled(dl, x, y, r, (big or chosen) and P.text or P.accent)
          if big or chosen then ImGui.DrawList_AddCircle(dl, x, y, r, P.accent, 0, 1.5) end
        end
      end
    end
    if box then
      ImGui.DrawList_AddRectFilled(dl, bxa, bya, bxb, byb, with_alpha(P.accent, 0x22))
      ImGui.DrawList_AddRect(dl, bxa, bya, bxb, byb, with_alpha(P.accent, 0xB0), 0, 0, 1.0)
    end
  end

  -- Ce que chaque pas de la première fenêtre joue : la note de SON pool
  -- local (qui change avec les accords), à sa place dans ce pool, nommée
  -- quand il y a la place.
  -- Avec le Polish appliqué ; une note tenue (Hold) montre sa durée.
  local _, th = ImGui.CalcTextSize(ctx, 'C')
  local q0, we0 = preview_window(p)
  local step_qn = PAT_GRIDS[p.grid].qn
  local step_px = m.iw / steps
  local hits = {}
  if q0 then
    hits = PAT_POLISH.plan(psnap, p, q0, we0, pat.harmony, nil)
    hits = PAT_POLISH.apply(hits, pat.rep_mode, pat.rep_max)
  end
  if #hits > 0 then
    local span = steps * step_qn
    local opts = pat_options()
    for _, hh in ipairs(hits) do
      local n = #hh.ladder
      local x = m.tx(hh.step / steps)
      local y = m.vy(n > 1 and (hh.idx - 1) / (n - 1) or 0)
      -- Restack : les voisines rejouées avec elle, en points plus petits
      -- reliés à la note.
      local stack = PAT_POLISH.stack(psnap, hh, opts)
      if stack then
        local pitch = hh.ladder[hh.idx].pitch
        for _, sn in ipairs(stack) do
          if sn.pitch ~= pitch then
            for i, rg in ipairs(hh.ladder) do
              if rg.pitch == sn.pitch then
                local ys = m.vy(n > 1 and (i - 1) / (n - 1) or 0)
                ImGui.DrawList_AddLine(dl, x, y, x, ys, with_alpha(P.accent, 0x70), 1.5)
                ImGui.DrawList_AddCircleFilled(dl, x, ys, 3.2, P.accent)
              end
            end
          end
        end
      end
      if hh.e - hh.s > step_qn * 1.5 then
        local x2 = m.tx(clamp((hh.e - q0) / span, 0, 1))
        ImGui.DrawList_AddLine(dl, x, y, x2, y, with_alpha(P.text, 0x90), 3.0)
      end
      ImGui.DrawList_AddCircleFilled(dl, x, y, 4.5, P.text)
      ImGui.DrawList_AddCircle(dl, x, y, 4.5, P.accent, 0, 1.5)
      local s = note_name(hh.ladder[hh.idx].pitch)
      local tw = ImGui.CalcTextSize(ctx, s)
      if step_px >= tw + 2 then ImGui.DrawList_AddText(dl, x - tw * 0.5, y - th - 6, P.muted, s) end
    end
  else
    for _, r in ipairs(p.rhythm) do
      if r.step < steps then
        local t = r.step / steps
        ImGui.DrawList_AddCircleFilled(dl, m.tx(t), m.vy(clamp(pat_motion_at(p, t), 0, 1)), 4.0, P.accent)
      end
    end
  end
  return changed, released
end

-- LE RYTHME : une piste sous le mouvement, aux mêmes pas. Glisser dans le
-- vide : peindre (un pas rempli par pas traversé) ; Alt + glisser : une
-- seule note, allongée ; glisser une note : la déplacer ; son bord droit :
-- la redimensionner ; clic droit (glissé ou non) : gommer.
local rhythm_drag = nil
local function rhythm_lane(ctx, p, w, h)
  ImGui.InvisibleButton(ctx, '##rhythm', w, h)
  local hovered = ImGui.IsItemHovered(ctx)
  local cx, cy = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  canvas_bg(ctx, dl, cx, cy, w, h, nil)

  local bar_qn = psnap and psnap.bar_qn or 4
  local beat_qn = psnap and psnap.denom and 4 / psnap.denom or 1
  local steps = pattern_steps(p, psnap)
  local step_qn = PAT_GRIDS[p.grid].qn
  local gutter = pat_gutter(ctx)
  local gx, gy = cx + gutter, cy + 6
  local gw, gh = w - 2 * gutter, h - 12
  local cw = gw / steps
  local function cell_x(s) return gx + s * cw end

  local lw, lh = ImGui.CalcTextSize(ctx, 'Rhythm')
  ImGui.DrawList_AddText(dl, gx - 8 - lw, cy + (h - lh) * 0.5, P.faint, 'Rhythm')

  -- Le même grid que la courbe : mesure, groupes, temps, subdivisions.
  for s = 0, steps do
    local lv = pat_grid_level(s * step_qn)
    local col, thick = nil, 1.0
    if lv >= 4 then col, thick = P.muted, 1.5
    elseif lv == 3 then col = with_alpha(P.muted, 0xB0)
    elseif lv == 2 then col = P.stroke_strong
    elseif cw >= 6 then col = P.stroke end
    if col then ImGui.DrawList_AddLine(dl, cell_x(s), gy, cell_x(s), gy + gh, col, thick) end
  end

  local mx, my = ImGui.GetMousePos(ctx)
  local ms = math.floor((mx - gx) / cw)
  local in_lane = hovered and mx >= gx and mx < gx + gw and my >= gy and my < gy + gh
  local hover_i, on_edge = nil, false
  if in_lane and not rhythm_drag then
    for i, r in ipairs(p.rhythm) do
      if ms >= r.step and ms < r.step + r.len then
        hover_i = i
        on_edge = mx > cell_x(r.step + r.len) - math.min(7, cw * 0.4)
      end
    end
  end
  local resize_ew = sym('MouseCursor_ResizeEW')
  if resize_ew and ((on_edge and not rhythm_drag) or (rhythm_drag and rhythm_drag.mode == 'resize')) then
    ImGui.SetMouseCursor(ctx, resize_ew)
  end

  -- La note qui couvre un pas, s'il y en a une.
  local function covering(s)
    for i, r in ipairs(p.rhythm) do
      if s >= r.step and s < r.step + r.len then return i end
    end
    return nil
  end
  -- Peindre / gommer tous les pas entre a et b.
  local function paint(a, b, erase)
    local did = false
    for s = math.max(0, math.min(a, b)), math.min(steps - 1, math.max(a, b)) do
      local i = covering(s)
      if erase and i then
        table.remove(p.rhythm, i)
        did = true
      elseif not erase and not i then
        p.rhythm[#p.rhythm + 1] = { step = s, len = 1 }
        did = true
      end
    end
    return did
  end

  local changed, released = false, false
  local alt = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Alt) ~= 0
  if in_lane and ImGui.IsMouseClicked(ctx, 0) then
    if hover_i then
      local r = p.rhythm[hover_i]
      rhythm_drag = on_edge and { mode = 'resize', r = r } or { mode = 'move', r = r, off = ms - r.step }
    elseif alt then
      -- Alt : une seule note, allongée en glissant.
      local r = { step = clamp(ms, 0, steps - 1), len = 1 }
      table.insert(p.rhythm, r)
      rhythm_drag = { mode = 'resize', r = r, moved = true }
      changed = true
    else
      -- Peindre : un pas rempli par pas traversé.
      rhythm_drag = { mode = 'paint', button = 0, last = clamp(ms, 0, steps - 1) }
      rhythm_drag.moved = paint(rhythm_drag.last, rhythm_drag.last, false)
      changed = rhythm_drag.moved
    end
  elseif in_lane and ImGui.IsMouseClicked(ctx, 1) then
    -- Gommer : clic droit, glissé ou non.
    rhythm_drag = { mode = 'erase', button = 1, last = clamp(ms, 0, steps - 1) }
    rhythm_drag.moved = paint(rhythm_drag.last, rhythm_drag.last, true)
    hover_i, changed = nil, rhythm_drag.moved
  end

  if rhythm_drag and (rhythm_drag.mode == 'paint' or rhythm_drag.mode == 'erase') then
    if ImGui.IsMouseDown(ctx, rhythm_drag.button) then
      local s = clamp(math.floor((mx - gx) / cw), 0, steps - 1)
      if s ~= rhythm_drag.last then
        if paint(rhythm_drag.last, s, rhythm_drag.mode == 'erase') then
          changed, rhythm_drag.moved = true, true
        end
        rhythm_drag.last = s
      end
    else
      released = rhythm_drag.moved or false
      rhythm_drag = nil
    end
  elseif rhythm_drag then
    if ImGui.IsMouseDown(ctx, 0) then
      local r = rhythm_drag.r
      local s = math.floor((mx - gx) / cw)
      if rhythm_drag.mode == 'resize' then
        local len = clamp(s - r.step + 1, 1, math.max(1, steps - r.step))
        if len ~= r.len then r.len, changed, rhythm_drag.moved = len, true, true end
      else
        local st = clamp(s - rhythm_drag.off, 0, math.max(0, steps - r.len))
        if st ~= r.step then r.step, changed, rhythm_drag.moved = st, true, true end
      end
    else
      released = rhythm_drag.moved or false
      rhythm_drag = nil
    end
  end
  table.sort(p.rhythm, function(a, b) return a.step < b.step end)

  for _, r in ipairs(p.rhythm) do
    if r.step < steps then
      local x1, x2 = cell_x(r.step) + 1, cell_x(math.min(r.step + r.len, steps)) - 1
      local lit = (hover_i and p.rhythm[hover_i] == r) or (rhythm_drag and rhythm_drag.r == r)
      ImGui.DrawList_AddRectFilled(dl, x1, gy + 2, x2, gy + gh - 2, lit and hover_of(P.accent) or P.accent, 3.0)
    end
  end
  return changed, released
end

local function pat_status()
  if not psnap then return 'Open a MIDI editor' end
  local n = #psnap.notes
  if n == 0 then return 'Select the chords / melody to reshape' end
  local s = string.format('%d note%s selected', n, n > 1 and 's' or '')
  if psnap.num then s = s .. string.format('  ·  %d/%d', psnap.num, psnap.denom) end
  if pat.applied then s = s .. string.format('  ·  %d notes made', psnap.out_count or 0) end
  return s
end

-- LES FORMES TOUTES FAITES (designer, 2026-11-16). Deux familles :
--  * géométriques : une courbe continue, répétée `cycles` fois sur le
--    pattern -- f(u) pour u dans [0, 1[ ;
--  * figures : une suite de places dans le pool, une par note du rythme,
--    répétée sur toutes les notes -- seq(m) avec m la taille du pool
--    (rang 1 = la plus grave). Ex. sur C E G (m = 3), Alberti = C G E G.
-- Toujours relatives au pool : elles jouent sur chaque accord.
local SHAPE_PRESETS = {
  { label = 'Ramp up', tip = 'Climbs from the lowest note of the pool to the highest, then starts again.',
    f = function(u) return u end, jump = true },
  { label = 'Ramp down', tip = 'Falls from the highest note to the lowest, then starts again.',
    f = function(u) return 1 - u end, jump = true },
  { label = 'Up & down', tip = 'A triangle: up to the top, back down.',
    f = function(u) return 1 - math.abs(2 * u - 1) end },
  { label = 'Down & up', tip = 'A valley: down to the bottom, back up.',
    f = function(u) return math.abs(2 * u - 1) end },
  { label = 'Wave', tip = 'A smooth wave between the bottom and the top.',
    f = function(u) return 0.5 - 0.5 * math.cos(2 * math.pi * u) end },
  { label = 'Square', tip = 'Low half, high half: two registers that answer each other.',
    f = function(u) return u < 0.5 and 0 or 1 end, square = true },
  { label = 'Rising waves', tip = 'Small waves that climb across the pattern (the waves repeat, the rise does not).',
    f = function(u) return 0.35 * (1 - math.abs(2 * u - 1)) end, rise = 0.65 },
  { sep = true, label = 'Figures (one place per rhythm note)' },
  { label = 'Arpeggio up', tip = 'Every note of the pool from the bottom up, one per rhythm note: C E G C E G...',
    seq = function(m) local s = {} for i = 1, m do s[i] = i end return s end },
  { label = 'Arpeggio down', tip = 'Every note of the pool from the top down: G E C G E C...',
    seq = function(m) local s = {} for i = 1, m do s[i] = m - i + 1 end return s end },
  { label = 'Arpeggio up-down', tip = 'Up then down without repeating the ends: C E G E C E G E...',
    seq = function(m)
      local s = {} for i = 1, m do s[#s + 1] = i end
      for i = m - 1, 2, -1 do s[#s + 1] = i end
      return s
    end },
  { label = 'Alberti bass', tip = 'Low, high, middle, high: C G E G (Mozart, Clementi...).',
    seq = function(m) local mid = math.max(1, math.floor((m + 1) / 2)) return { 1, m, mid, m } end },
  { label = 'Low pedal', tip = 'The lowest note comes back between each other note, which climbs: C E C G C E...',
    seq = function(m)
      local s = {} for i = 2, math.max(2, m) do s[#s + 1] = 1; s[#s + 1] = math.min(i, m) end
      return s
    end },
  { label = 'High pedal', tip = 'The highest note comes back between each other note, which falls: G E G C G E...',
    seq = function(m)
      local s = {} for i = m - 1, 1, -1 do s[#s + 1] = m; s[#s + 1] = i end
      if #s == 0 then s = { m } end
      return s
    end },
  { label = 'Travis picking', tip = 'Thumb on the bass notes, fingers on top, interlocked: low, high, 2nd, 3rd...',
    seq = function(m)
      if m < 4 then return { 1, m, math.min(2, m), m } end
      return { 1, m, 2, m - 1 }
    end },
  { label = 'Low / high', tip = 'Bass and top alternate: the stride / oom-pah of the pool.',
    seq = function(m) return { 1, m } end },
  { label = 'Trill on top', tip = 'The top note and the one under it, alternating.',
    seq = function(m) return { m, math.max(1, m - 1) } end },
}

-- Applique une forme au mouvement de `p`. Les figures ont besoin d'un
-- rythme : sans rythme, chaque pas est rempli.
local function apply_shape(p, sh, cycles, pool_size)
  local E = 1e-4
  local pts = {}
  if sh.f then
    local c = math.max(1, cycles)
    for k = 0, c - 1 do
      if sh.square then
        -- Deux paliers : bas puis haut.
        local t0, t1 = k / c, (k + 1) / c
        pts[#pts + 1] = { t = t0, v = 0 }
        pts[#pts + 1] = { t = (t0 + t1) / 2 - E, v = 0 }
        pts[#pts + 1] = { t = (t0 + t1) / 2, v = 1 }
        pts[#pts + 1] = { t = t1 - E, v = 1 }
      else
        -- Une rampe : ses deux bouts (le saut au cycle suivant) ; sinon la
        -- courbe échantillonnée.
        local n = sh.jump and 1 or 24
        for i = 0, n do
          local u = i / n
          if sh.jump and i == n then u = 1 - E end
          local t = (k + u) / c
          pts[#pts + 1] = { t = t, v = sh.f(u) + (sh.rise or 0) * t }
        end
      end
    end
  else
    local steps = pattern_steps(p, psnap)
    if #p.rhythm == 0 then
      for s = 0, steps - 1 do p.rhythm[#p.rhythm + 1] = { step = s, len = 1 } end
    end
    local m = math.max(1, pool_size)
    local seq = sh.seq(m)
    local list = {}
    for _, r in ipairs(p.rhythm) do if r.step < steps then list[#list + 1] = r end end
    for k, r in ipairs(list) do
      local idx = seq[((k - 1) % #seq) + 1]
      local v = m > 1 and (idx - 1) / (m - 1) or 0
      local t0 = k == 1 and 0 or r.step / steps
      local t1 = list[k + 1] and list[k + 1].step / steps - E or 1
      pts[#pts + 1] = { t = t0, v = v }
      if t1 > t0 + E then pts[#pts + 1] = { t = t1, v = v } end
    end
  end
  if #pts < 2 then return end
  for _, pt in ipairs(pts) do pt.t, pt.v = clamp(pt.t, 0, 1), clamp(pt.v, 0, 1) end
  table.sort(pts, function(a, b) return a.t < b.t end)
  if pts[1].t > 0 then table.insert(pts, 1, { t = 0, v = pts[1].v }) end
  if pts[#pts].t < 1 then pts[#pts + 1] = { t = 1, v = pts[#pts].v } end
  p.motion = pts
end

-- La rangée au-dessus du mouvement : les formes, et le ×N du pattern.
-- ×N (designer, 2026-11-21) : la courbe -- dessinée à la main ou toute
-- faite -- est UN cycle, répété N fois sur le pattern (p.cycles) ; une
-- forme géométrique ne génère donc qu'un cycle. Une figure suit le rythme
-- de tout le pattern : elle remet ×1.
local shape_last = nil   -- la dernière forme posée (cochée dans le menu)
local function shape_bar(ctx, p, w)
  local changed, picked = false, false
  local start_x = ImGui.GetCursorPosX(ctx)
  local cw = 70
  ImGui.SetNextItemWidth(ctx, math.min(220, w - cw - 8))
  if ImGui.BeginCombo(ctx, '##shapes', 'Draw a shape...') then
    for i, sh in ipairs(SHAPE_PRESETS) do
      if sh.sep then
        ImGui.Separator(ctx)
        text_coloured(ctx, P.faint, sh.label)
      else
        if ImGui.Selectable(ctx, sh.label .. '##shape' .. i, shape_last == sh) then
          shape_last = sh
          apply_shape(p, sh, 1, #first_ladder(p))
          if not sh.f then p.cycles = 1 end
          changed, picked = true, true
        end
        tip(ctx, sh.tip)
      end
    end
    ImGui.EndCombo(ctx)
  end
  tip(ctx, 'Replaces the curve with a ready-made shape: geometric (repeated ×N over the pattern) or a classic figure (one place in the pool per rhythm note, ×1). Always relative to the pool: it plays on every chord.')
  ImGui.SameLine(ctx, 0, 4)
  ImGui.SetNextItemWidth(ctx, cw)
  local cc, cv = ImGui.SliderInt(ctx, '##shapecycles', p.cycles or 1, 1, 16, '×%d')
  tip(ctx, 'How many times the curve repeats over the pattern -- drawn by hand or ready-made (×4 on a 1-bar pattern: once per beat). Editing one repeat edits them all.')
  if cc then p.cycles, changed = clamp(cv, 1, 16), true end
  local released = picked or ImGui.IsItemDeactivatedAfterEdit(ctx)

  ImGui.SameLine(ctx, 0, 8)
  if solid_button(ctx, 'Snap##patsnap', 0, 0, pat.snap) then pat.snap = not pat.snap end
  tip(ctx, 'Snap to the grid: drawing the curve (or the limits) sticks to the rhythm steps in time and to the notes of the pool in height. With Alt, straight lines from grid point to grid point.')

  -- À droite, comme l'onglet Envelopes :  Edit [Curve|Limits]  Limits [Rescale|Clip]
  local edit_w = ImGui.CalcTextSize(ctx, 'Edit') + CAPTION_GAP + segmented_width(ctx, PAT_EDIT_MODES)
  local ops_w = ImGui.CalcTextSize(ctx, 'Limits') + CAPTION_GAP + segmented_width(ctx, PAT_RANGE_OPS)
  ImGui.SameLine(ctx, 0, 0)
  local row_x = ImGui.GetCursorPosX(ctx)
  ImGui.SetCursorPosX(ctx, math.max(row_x + PANEL_GAP, start_x + w - edit_w - PANEL_GAP - ops_w))
  caption(ctx, 'Edit')
  local mode = segmented(ctx, 'patedit', PAT_EDIT_MODES, pat_edit, true)
  if mode then pat_edit = mode end
  ImGui.SameLine(ctx, 0, PANEL_GAP)
  local limits_mode = pat_edit == 'limits'
  if not limits_mode then ImGui.BeginDisabled(ctx) end
  caption(ctx, 'Limits')
  if not limits_mode then ImGui.EndDisabled(ctx) end
  p.limits = p.limits or PAT_POLISH.default_limits()
  local op = segmented(ctx, 'patrangeop', PAT_RANGE_OPS, p.limits.op, limits_mode)
  if op then p.limits.op, changed, released = op, true, true end
  return changed, released
end

-- LA BIBLIOTHÈQUE : des patterns nommés, gardés pour tous les projets
-- (ExtState persistant) ; une ligne par entrée, "nom<TAB>pattern". Copy /
-- Paste passent par le presse-papier (texte "DMPAT1:...") : à coller dans
-- une autre machine, un message, une note.
local LIB_KEY, CLIP_TAG = 'pat_library', 'DMPAT1:'
local library = nil
local function lib_sort()
  table.sort(library, function(a, b) return a.name:lower() < b.name:lower() end)
end
local function lib_load()
  library = {}
  for line in (reaper.GetExtState(EXT_SECTION, LIB_KEY) or ''):gmatch('[^\n]+') do
    local name, text = line:match('^([^\t]+)\t(.+)$')
    if name then library[#library + 1] = { name = name, text = text } end
  end
  lib_sort()
end
local function lib_store()
  local out = {}
  for _, e in ipairs(library) do out[#out + 1] = e.name .. '\t' .. e.text end
  reaper.SetExtState(EXT_SECTION, LIB_KEY, table.concat(out, '\n'), true)
end
-- Un nom sans les séparateurs des formats.
local function clean_name(s)
  s = (s or ''):gsub('[|#\t\n;,]', ' ')
  return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

-- Le pattern du texte, posé dans `p` (qui garde sa lettre).
local function load_into(p, text)
  local src = patterns_from_text(text)[1]
  if not src then return false end
  p.bars, p.grid, p.range = src.bars, src.grid, src.range
  p.rhythm, p.motion, p.limits, p.gen = src.rhythm, src.motion, src.limits, src.gen
  p.cycles = src.cycles or 1
  return true
end

local lib_name = ''
-- Retourne changed (le pattern courant a été remplacé).
local function library_row(ctx, p, lw)
  if not library then lib_load() end
  local changed = false
  local bw3 = math.floor((lw - 8) / 3)
  if solid_button(ctx, 'Library##patlib', bw3, 0) then
    lib_name = ''
    ImGui.OpenPopup(ctx, 'pat_library')
  end
  tip(ctx, 'Your saved patterns, available in every project: save the current one under a name, load one into it.')
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, 'Copy##patcopy', bw3, 0) then
    ImGui.SetClipboardText(ctx, CLIP_TAG .. patterns_to_text({ p }))
  end
  tip(ctx, 'Copies pattern ' .. p.name .. ' to the clipboard as text: paste it in another REAPER, a message, a note...')
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, 'Paste##patpaste', lw - 2 * bw3 - 8, 0) then
    local clip = ImGui.GetClipboardText(ctx) or ''
    local body = clip:match('^%s*' .. CLIP_TAG .. '(.+)$')
    if body and load_into(p, body) then changed = true end
  end
  tip(ctx, 'Replaces pattern ' .. p.name .. ' with a pattern copied with Copy (from here or elsewhere).')

  if ImGui.BeginPopup(ctx, 'pat_library') then
    caption(ctx, 'Save ' .. p.name .. ' as')
    ImGui.SetNextItemWidth(ctx, 180)
    local _, nm = ImGui.InputTextWithHint(ctx, '##libname', 'name', lib_name)
    lib_name = nm or lib_name
    ImGui.SameLine(ctx, 0, 4)
    local name = clean_name(lib_name)
    if name == '' then ImGui.BeginDisabled(ctx) end
    if solid_button(ctx, 'Save##libsave', 60, 0, true) and name ~= '' then
      local text = patterns_to_text({ p })
      local found = false
      for _, e in ipairs(library) do
        if e.name:lower() == name:lower() then e.text, found = text, true end
      end
      if not found then library[#library + 1] = { name = name, text = text } end
      lib_sort()
      lib_store()
      lib_name = ''
    end
    tip(ctx, 'Saves the rhythm, curve, length and grid of pattern ' .. p.name .. '. A name already in the library is overwritten.')
    if name == '' then ImGui.EndDisabled(ctx) end

    ImGui.Separator(ctx)
    if #library == 0 then text_coloured(ctx, P.faint, 'No saved pattern yet') end
    local del = nil
    for i, e in ipairs(library) do
      if ImGui.Selectable(ctx, e.name .. '##lib' .. i, false, 0, 200, 0) then
        if load_into(p, e.text) then changed = true end
      end
      tip(ctx, 'Loads "' .. e.name .. '" into pattern ' .. p.name .. '.')
      ImGui.SameLine(ctx, 0, 6)
      if ImGui.SmallButton(ctx, 'Delete##libdel' .. i) then del = i end
      tip(ctx, 'Removes "' .. e.name .. '" from the library.')
    end
    if del then
      table.remove(library, del)
      lib_store()
    end
    ImGui.EndPopup(ctx)
  end
  return changed
end

-- LE GÉNÉRATEUR DE RYTHME, à la Tessera (designer, 2026-11-16) : jusqu'à
-- 4 CERCLES euclidiens concentriques -- chacun Pulse (coups), Step (pas du
-- cercle), Rotation -- qui font tous un tour en un même CYCLE (un temps,
-- une mesure...). Fusion par expansion temporelle : le pas i d'un cercle
-- de n pas tombe à i / n du cycle, posé sur la grille du pattern ; deux
-- cercles qui coïncident ne font qu'une note. Des pas différents (3 et 4)
-- donnent les polyrythmes. Le réglage est gardé dans le pattern (p.gen) :
-- chaque changement régénère le rythme, qui reste éditable à la main.
local MAX_CIRCLES = 4
local GS = { sel = 1 }     -- le cercle sélectionné
local gen_open = false     -- la fenêtre volante du générateur est-elle ouverte ?

local GEN_CYCLES = {
  { label = 'Cycle: 1 beat', beats = 1, tip = 'Each circle turns once per beat.' },
  { label = 'Cycle: 1 bar', bars = 1, tip = 'Each circle turns once per bar.' },
  { label = 'Cycle: 2 bars', bars = 2, tip = 'Each circle turns once every 2 bars.' },
  { label = 'Cycle: 4 bars', bars = 4, tip = 'Each circle turns once every 4 bars.' },
  { label = 'Cycle: whole pattern', whole = true, tip = 'Each circle turns once over the whole pattern.' },
}

-- Les classiques euclidiens (Toussaint), et quelques superpositions.
local GEN_PRESETS = {
  { label = 'Four on the floor  E(4,16)', c = { { 4, 16, 0 } } },
  { label = 'Four + offbeats', c = { { 4, 16, 0 }, { 4, 16, 2 } } },
  { label = 'Tresillo  E(3,8)', c = { { 3, 8, 0 } } },
  { label = 'Cinquillo  E(5,8)', c = { { 5, 8, 0 } } },
  { label = 'Bossa nova  E(5,16)', c = { { 5, 16, 0 } } },
  { label = 'Samba  E(7,16)', c = { { 7, 16, 0 } } },
  { label = 'West African bell  E(7,12)', c = { { 7, 12, 0 } } },
  { label = 'Cumbia  E(3,4)', c = { { 3, 4, 0 } } },
  { label = 'Khafif-e-ramal  E(2,5)', c = { { 2, 5, 0 } } },
  { label = 'Ruchenitza  E(4,7)', c = { { 4, 7, 0 } } },
  { label = 'Aksak  E(4,9)', c = { { 4, 9, 0 } } },
  { label = '3 against 2', c = { { 2, 2, 0 }, { 3, 3, 0 } } },
  { label = '3 against 4', c = { { 4, 4, 0 }, { 3, 3, 0 } } },
  { label = 'Tresillo + four on the floor', c = { { 4, 16, 0 }, { 3, 8, 0 } } },
}

local function default_gen()
  return { circles = { { pulses = 3, steps = 8, rot = 0 } }, cycle = 2, legato = 0 }
end

-- Le motif d'un cercle (partagé avec le pattern de vélocité).
local circle_hits = VPAT.hits

-- La durée d'un cycle, en noires.
local function cycle_qn(p)
  local cy = GEN_CYCLES[p.gen.cycle] or GEN_CYCLES[2]
  local bar_qn = psnap and psnap.bar_qn or 4
  local beat_qn = (psnap and psnap.denom) and 4 / psnap.denom or 1
  if cy.whole then
    -- La longueur du pattern, indépendante de la grille (qui va s'adapter).
    if p.bars == 0 and psnap and psnap.qn0 then return psnap.qn_end - psnap.qn0 end
    return math.max(1, p.bars) * bar_qn
  end
  if cy.beats then return cy.beats * beat_qn end
  return cy.bars * bar_qn
end

-- Le rythme de p, depuis ses cercles. Retourne les cercles qui ne tombent
-- pas juste sur la grille (arrondis), pour le dire.
-- LA GRILLE SUIT LES CERCLES (designer, 2026-11-16) : un pas de grille =
-- un pas de cercle. Avec plusieurs cercles, la grille où tombent tous
-- leurs pas : cycle / PPCM(steps) (3 et 4 pas sur une mesure -> 12 ->
-- 1/8 T). Une grille du menu si elle est égale, sinon elle est créée (1/5,
-- 1/7...). Trop fine (sous 1/128) : on garde la grille et on arrondit.
local function fit_grid(p)
  local function gcd(a, b) while b ~= 0 do a, b = b, a % b end return a end
  local L = 1
  for _, c in ipairs(p.gen.circles) do
    local n = clamp(math.floor(c.steps), 1, 64)
    if c.pulses > 0 then L = L // gcd(L, n) * n end
  end
  local exact = cycle_qn(p) / L
  if exact < 1 / 32 - 1e-9 then return end
  p.grid = PAT_POLISH.grid_for_qn(exact)
end

local function generate_rhythm(p)
  p.gen = p.gen or default_gen()
  fit_grid(p)
  local steps = pattern_steps(p, psnap)
  local step_qn = PAT_GRIDS[p.grid].qn
  local total = steps * step_qn
  local cyc = math.max(step_qn, cycle_qn(p))
  local on, rounded = {}, {}
  -- Quantize length : la longueur d'un pas du cercle qui joue la note, en
  -- pas de grille ; plusieurs cercles sur le même pas : le plus long.
  local qlen = {}
  local q0 = 0
  while q0 < total - 1e-9 do
    for ci, c in ipairs(p.gen.circles) do
      local hits, n = circle_hits(c)
      local cstep = math.max(1, math.floor(cyc / n / step_qn + 0.5))
      for i in pairs(hits) do
        local x = (q0 + cyc * i / n) / step_qn
        local s = math.floor(x + 0.5)
        if math.abs(x - s) > 1e-6 then rounded[ci] = true end
        if s < steps then
          on[s] = true
          qlen[s] = math.max(qlen[s] or 1, cstep)
        end
      end
    end
    q0 = q0 + cyc
  end
  local list = {}
  for s = 0, steps - 1 do if on[s] then list[#list + 1] = s end end
  local rhythm = {}
  local legato = p.gen.legato or 0
  for k, s in ipairs(list) do
    local gap = (list[k + 1] or steps) - s
    -- Sans Quantize : un pas de grille ; avec : un pas de son cercle. Le
    -- Legato allonge de là jusqu'à la note suivante.
    local len
    if p.gen.qlen then
      local base = math.min(qlen[s] or 1, gap)
      len = base + (gap - base) * legato
    else
      len = gap * legato
    end
    rhythm[#rhythm + 1] = { step = s, len = clamp(math.floor(len + 0.5), 1, gap) }
  end
  p.rhythm = rhythm
  return rounded
end

-- LES CERCLES : le plus grand dehors (le premier), "+" au centre pour en
-- ajouter, clic sur un anneau pour le choisir. `S.sel` : le cercle choisi.
-- Partagé avec le pattern de vélocité : un cercle qui a un `level` dessine
-- ses coups à sa taille.
local CIRCLE_SIZE = 230
local function circles_view(ctx, circles, S)
  local changed = false
  local size = CIRCLE_SIZE
  ImGui.InvisibleButton(ctx, '##gencircles', size, size)
  local hovered = ImGui.IsItemHovered(ctx)
  local x0, y0 = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  local cx, cy = x0 + size / 2, y0 + size / 2
  local R, gap = size / 2 - 12, 22
  local mx, my = ImGui.GetMousePos(ctx)
  local dist = math.sqrt((mx - cx) ^ 2 + (my - cy) ^ 2)
  S.sel = clamp(S.sel, 1, #circles)

  -- Le "+" au centre.
  local plus_r = 13
  local on_plus = hovered and dist <= plus_r and #circles < MAX_CIRCLES
  if #circles < MAX_CIRCLES then
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, plus_r, on_plus and hover_of(P.accent) or P.bg)
    ImGui.DrawList_AddCircle(dl, cx, cy, plus_r, P.accent, 0, 1.5)
    ImGui.DrawList_AddLine(dl, cx - 6, cy, cx + 6, cy, P.text, 2.0)
    ImGui.DrawList_AddLine(dl, cx, cy - 6, cx, cy + 6, P.text, 2.0)
  end

  -- L'anneau sous la souris.
  local ring_hover = nil
  if hovered and not on_plus then
    for i = 1, #circles do
      if math.abs(dist - (R - (i - 1) * gap)) <= gap / 2 then ring_hover = i end
    end
  end

  if hovered and ImGui.IsMouseClicked(ctx, 0) then
    if on_plus then
      local s = circles[S.sel] or { pulses = 3, steps = 8, rot = 0 }
      circles[#circles + 1] = { pulses = s.pulses, steps = s.steps, rot = s.rot,
                                level = s.level and VPAT.LEVELS[#circles + 1] }
      S.sel, changed = #circles, true
    elseif ring_hover then
      S.sel = ring_hover
    end
  end

  -- Les anneaux, du plus petit au plus grand pour que le choisi soit dessus.
  for i = #circles, 1, -1 do
    local c = circles[i]
    local r = R - (i - 1) * gap
    local sel, lit = i == S.sel, i == ring_hover
    local alpha = sel and 0xFF or (lit and 0xC0 or 0x70)
    ImGui.DrawList_AddCircle(dl, cx, cy, r, with_alpha(sel and P.stroke_strong or P.stroke, alpha), 0, sel and 1.5 or 1.0)
    local hits, n = circle_hits(c)
    for j = 0, n - 1 do
      local a = -math.pi / 2 + 2 * math.pi * j / n
      local px, py = cx + r * math.cos(a), cy + r * math.sin(a)
      if hits[j] then
        local rr = (sel and 5.5 or 4.0) * (c.level and (0.55 + 0.45 * c.level) or 1)
        ImGui.DrawList_AddCircleFilled(dl, px, py, rr, with_alpha(P.accent, alpha))
        ImGui.DrawList_AddCircle(dl, px, py, rr, with_alpha(P.text, sel and 0xC0 or 0x50), 0, 1.0)
      else
        ImGui.DrawList_AddCircleFilled(dl, px, py, sel and 2.6 or 2.0, with_alpha(P.muted, alpha))
      end
    end
  end
  if on_plus then tip(ctx, 'Add a circle (up to 4): its hits are merged with the others.') end
  return changed
end

-- Le bouton et sa fenêtre : les cercles en haut, les réglages du cercle
-- choisi en dessous ; chaque réglage régénère le rythme en direct.
local function generator_button(ctx, p)
  local changed, released = false, false
  if solid_button(ctx, 'Generate rhythm##patgen', 0, 0, gen_open) then
    gen_open = not gen_open
    if gen_open then
      -- À côté de la souris à la première ouverture ; ensuite, où on l'a laissée.
      local mx, my = ImGui.GetMousePos(ctx)
      ImGui.SetNextWindowPos(ctx, mx + 20, my - CIRCLE_SIZE - 160, sym('Cond_FirstUseEver') or 0)
    end
  end
  tip(ctx, 'Opens the rhythm generator in its own window: up to 4 Euclidean circles (Pulse, Step, Rotation), merged together, as in Tessera. It edits the current pattern.')
  if not gen_open then return false, false end

  -- LA FENÊTRE VOLANTE : elle suit le pattern courant (son nom au titre ;
  -- "###" garde la même fenêtre d'un pattern à l'autre).
  local flags = (sym('WindowFlags_AlwaysAutoResize') or 0) | (sym('WindowFlags_NoCollapse') or 0)
  local visible, open = ImGui.Begin(ctx, 'Rhythm generator  ·  pattern ' .. p.name .. '###pat_gen_window', true, flags)
  if open == false then gen_open = false end
  -- ReaImGui : End seulement si Begin a retourné true.
  if not visible then return false, false end
  p.gen = p.gen or default_gen()
  local G = p.gen
  local rounded = {}
  local function regen() rounded = generate_rhythm(p); changed = true end

  if circles_view(ctx, G.circles, GS) then regen(); released = true end
  ImGui.Dummy(ctx, 0, 4)
  ImGui.BeginGroup(ctx)
  local w = CIRCLE_SIZE
  local c = G.circles[GS.sel]

  -- Les cercles, en boutons ; Delete retire le choisi.
  for i = 1, #G.circles do
    if i > 1 then ImGui.SameLine(ctx, 0, 4) end
    if solid_button(ctx, 'Circle ' .. i .. '##gensel' .. i, 0, 0, i == GS.sel) then GS.sel = i end
    tip(ctx, 'Edit circle ' .. i .. ' (circle 1 is the outer one).')
  end
  if #G.circles > 1 then
    ImGui.SameLine(ctx, 0, 8)
    if ImGui.SmallButton(ctx, 'Delete##gendel') then
      table.remove(G.circles, GS.sel)
      GS.sel = clamp(GS.sel, 1, #G.circles)
      c = G.circles[GS.sel]
      regen(); released = true
    end
    tip(ctx, 'Removes circle ' .. GS.sel .. '.')
  end

  local function int_slider(label, key, lo, hi, fmt, tipt)
    ImGui.SetNextItemWidth(ctx, w - 70)
    local ch, v = ImGui.SliderInt(ctx, label .. '##gen' .. key, c[key], lo, hi, fmt)
    tip(ctx, tipt)
    if ch then
      c[key] = v
      c.pulses = clamp(c.pulses, 0, c.steps)
      c.rot = clamp(c.rot, 0, math.max(0, c.steps - 1))
      regen()
    end
    if ImGui.IsItemDeactivatedAfterEdit(ctx) then released = true end
  end
  int_slider('Pulse', 'pulses', 0, c.steps, '%d', 'How many hits on this circle.')
  int_slider('Step', 'steps', 1, 64, '%d', 'How many steps on this circle. Circles with different steps make polyrhythms (3 against 4...).')
  int_slider('Rotation', 'rot', 0, math.max(0, c.steps - 1), '%d', 'Turns the hits of this circle clockwise, step by step.')

  local cc, ci = combo(ctx, '##gencycle', GEN_CYCLES, G.cycle, w)
  tip(ctx, 'How long one turn of the circles lasts. The circles repeat over the pattern.')
  if cc then G.cycle = ci; regen(); released = true end

  ImGui.SetNextItemWidth(ctx, w - 70)
  local lc, lv = ImGui.SliderDouble(ctx, 'Legato##genlegato', G.legato or 0, 0, 1, '%.2f')
  tip(ctx, '0: every note one grid step long (with Quantize length: one step of its circle). 1: every note held until the next one.')
  if lc then G.legato = lv; regen() end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then released = true end

  local qc, qv = ImGui.Checkbox(ctx, 'Quantize length##genqlen', G.qlen or false)
  tip(ctx, 'Each note lasts one step of the circle that plays it: a note of a 16-step circle is a 1/16, one of a 32-step circle a 1/32 (on a one-bar cycle). Two circles on the same step: the longer one. Never past the next note.')
  if qc then G.qlen = qv; regen(); released = true end

  ImGui.SetNextItemWidth(ctx, w)
  if ImGui.BeginCombo(ctx, '##genpresets', 'Euclidean classics...') then
    for i, pr in ipairs(GEN_PRESETS) do
      if ImGui.Selectable(ctx, pr.label .. '##genpr' .. i, false) then
        G.circles = {}
        for j, t in ipairs(pr.c) do G.circles[j] = { pulses = t[1], steps = t[2], rot = t[3] } end
        GS.sel = 1
        regen(); released = true
      end
    end
    ImGui.EndCombo(ctx)
  end
  tip(ctx, 'Well-known Euclidean rhythms (Toussaint) and a few layered ones. They replace the circles.')

  -- Les cercles qui ne tombent pas sur la grille : arrondis.
  if not changed then
    -- (calcul léger, pour l'avertissement seulement)
    local steps_qn = PAT_GRIDS[p.grid].qn
    local cyc = cycle_qn(p)
    for ci2, c2 in ipairs(G.circles) do
      local x = cyc / math.max(1, c2.steps) / steps_qn
      if math.abs(x - math.floor(x + 0.5)) > 1e-6 then rounded[ci2] = true end
    end
  end
  local names = {}
  for i = 1, #G.circles do if rounded[i] then names[#names + 1] = tostring(i) end end
  if #names > 0 then
    ImGui.PushTextWrapPos(ctx, ImGui.GetCursorPosX(ctx) + w)
    text_coloured(ctx, P.muted, 'Circle ' .. table.concat(names, ', ') .. ': its steps do not fall on the '
      .. PAT_GRIDS[p.grid].label .. ' grid and are rounded to it. A finer or triplet grid keeps them exact.')
    ImGui.PopTextWrapPos(ctx)
  end
  ImGui.EndGroup(ctx)
  ImGui.End(ctx)
  return changed, released
end

-- L'HISTORIQUE du Pattern : la courbe, le rythme, les limites et les
-- réglages ne sont pas dans le MIDI, donc pas dans l'undo de REAPER. Un
-- état est empilé à chaque fin d'édition (relâchement) ; Ctrl+Z / Ctrl+Y
-- dans l'onglet les parcourent, et réappliquent si le pattern l'est.
local hist = { undo = {}, redo = {}, last = nil }
local HIST_MAX = 200

local function pat_state()
  return table.concat({ patterns_to_text(pat.patterns), pat.current, pat.sequence or '', pat.leftover,
                        pat.harmony, pat.rep_mode, pat.rep_max, pat.restack and 1 or 0,
                        pat.restack_local and 1 or 0, pat.restack_unit }, '\1')
end

local function pat_restore(s)
  local f = {}
  for field in (s .. '\1'):gmatch('([^\1]*)\1') do f[#f + 1] = field end
  pat.patterns = patterns_from_text(f[1])
  pat.current = clamp(math.floor(tonumber(f[2]) or 1), 1, #pat.patterns)
  pat.sequence, pat.leftover = f[3] or '', f[4] or pat.leftover
  pat.harmony = clamp(math.floor(tonumber(f[5]) or 1), 1, #PAT_HARMONY)
  pat.rep_mode, pat.rep_max = f[6] or 'keep', clamp(math.floor(tonumber(f[7]) or 2), 1, 8)
  pat.restack, pat.restack_local, pat.restack_unit = f[8] == '1', f[9] == '1', f[10] or 'beat'
end

-- À la fin d'une édition : l'état d'avant part dans l'historique.
local function hist_mark()
  local now = pat_state()
  if hist.last and now ~= hist.last then
    hist.undo[#hist.undo + 1] = hist.last
    if #hist.undo > HIST_MAX then table.remove(hist.undo, 1) end
    hist.redo = {}
  end
  hist.last = now
end

-- Apply et Reset sont aussi des pas de l'historique (des marques, pas des
-- états) : Ctrl+Z juste après Apply remet les notes d'origine.
local MARK_APPLY, MARK_RESET = '\2apply', '\2reset'
local function hist_action(mark)
  hist_mark()
  hist.undo[#hist.undo + 1] = mark
  hist.redo = {}
end

-- Ctrl+Z (redo = false) / Ctrl+Y ; false si l'historique est vide.
local function pat_undo(redo)
  local from, to = redo and hist.redo or hist.undo, redo and hist.undo or hist.redo
  if #from == 0 then return false end
  local s = table.remove(from)
  if s == MARK_APPLY or s == MARK_RESET then
    to[#to + 1] = s
    if psnap and #psnap.notes > 0 then
      -- Défaire Apply = Reset ; défaire Reset = Apply ; refaire, l'inverse.
      local apply = (s == MARK_APPLY) == redo
      pat_apply(not apply)
      commit_undo(psnap.take, apply and 'Apply note pattern' or 'Reset note pattern')
    end
    return true
  end
  to[#to + 1] = hist.last or pat_state()
  pat_restore(s)
  hist.last = s
  if psnap and #psnap.notes > 0 and pat.applied then
    pat_apply()
    commit_undo(psnap.take, redo and 'Redo note pattern edit' or 'Undo note pattern edit')
  end
  return true
end

local PAT_HINT ='Curve: drag to draw (Shift straight · Ctrl flat · Shift+Alt move · Double-click flat) · Alt+click: add / drag a point, Alt+right-click: remove · Right-drag: select points, drag one to move them, Delete  ·  Rhythm: drag to paint, Alt+drag one long note, right-drag to erase'

local function pat_tab(ctx, avail_w, avail_h)
  local enabled = psnap ~= nil and #psnap.notes > 0
  local frame_h = ImGui.GetFrameHeight(ctx)
  pat.current = clamp(pat.current, 1, #pat.patterns)
  local p = pat.patterns[pat.current]
  local any_c, any_r = false, false
  local lw = PAT_LEFT_W

  -- Colonne de gauche : les patterns, la séquence, les réglages, l'action.
  ImGui.BeginGroup(ctx)
  caption(ctx, 'Patterns')
  ImGui.NewLine(ctx)
  for i, q in ipairs(pat.patterns) do
    if i > 1 then ImGui.SameLine(ctx, 0, 4) end
    if solid_button(ctx, q.name .. '##pat' .. i, 30, 0, i == pat.current) then pat.current = i end
    tip(ctx, 'Edit pattern ' .. q.name .. (#q.rhythm == 0 and ' (no rhythm yet)' or ''))
  end
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, '+##patadd', 30, 0) and #pat.patterns < 26 then
    local np = new_pattern(next_pattern_name())
    np.bars, np.grid, np.range = p.bars, p.grid, p.range
    pat.patterns[#pat.patterns + 1] = np
    pat.current = #pat.patterns
    any_r = true
  end
  tip(ctx, 'A new empty pattern (same length, grid and range as the current one). Add its letter to the sequence to play it.')

  local bw3 = math.floor((lw - 8) / 3)
  if solid_button(ctx, 'Duplicate##pat', bw3, 0) and #pat.patterns < 26 then
    pat.patterns[#pat.patterns + 1] = copy_pattern(p, next_pattern_name())
    pat.current = #pat.patterns
    any_r = true
  end
  tip(ctx, 'A copy of the current pattern, under a new letter.')
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, 'Clear##pat', bw3, 0) then
    p.rhythm, p.motion = {}, { { t = 0, v = 0 }, { t = 1, v = 0 } }
    p.limits = PAT_POLISH.default_limits(p.limits and p.limits.op)
    any_c, any_r = true, true
  end
  tip(ctx, 'Empties the rhythm, flattens the curve and resets the limits of the current pattern.')
  ImGui.SameLine(ctx, 0, 4)
  -- L'état grisé est lu UNE fois : supprimer change le compte entre les deux.
  local last_one = #pat.patterns <= 1
  if last_one then ImGui.BeginDisabled(ctx) end
  if solid_button(ctx, 'Delete##pat', lw - 2 * bw3 - 8, 0) and not last_one then
    table.remove(pat.patterns, pat.current)
    pat.current = clamp(pat.current, 1, #pat.patterns)
    p = pat.patterns[pat.current]
    any_c, any_r = true, true
  end
  if last_one then ImGui.EndDisabled(ctx) end
  tip(ctx, 'Deletes the current pattern.')
  if library_row(ctx, p, lw) then any_c, any_r = true, true end

  ImGui.Dummy(ctx, 0, 2)
  caption(ctx, 'Sequence')
  ImGui.NewLine(ctx)
  ImGui.SetNextItemWidth(ctx, lw)
  local sc, seq = ImGui.InputTextWithHint(ctx, '##seq', 'A B  (empty: all, in order)', pat.sequence or '')
  tip(ctx, 'The order the patterns follow over the selection, looped: "A B", "A A B A"... An unknown letter is ignored.')
  if sc then pat.sequence, any_c = seq, true end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then any_r = true end

  ImGui.Dummy(ctx, 0, 2)
  caption(ctx, 'Pattern ' .. p.name)
  ImGui.NewLine(ctx)
  ImGui.SetNextItemWidth(ctx, lw)
  local length_items = { { label = 'Whole selection', tip = 'The rhythm and the curve are stretched over the whole selection.' } }
  for b = 1, 8 do
    length_items[b + 1] = { label = b == 1 and '1 bar' or (b .. ' bars'),
      tip = 'The pattern lasts ' .. b .. ' bar(s) and repeats over the selection, following the sequence.' }
  end
  local bc, li_len = combo(ctx, '##bars', length_items, p.bars + 1, lw)
  tip(ctx, 'What the pattern is stretched over: the whole selection, or a number of bars repeated with the sequence.')
  if bc then p.bars, any_c, any_r = li_len - 1, true, true end

  -- Le menu, rangé : droites, triolets, pointées (PAT_GRIDS garde ses index).
  local GRID_ORDER = { 7, 8, 1, 2, 3, 4, 9, 10, 5, 6, 11, 12, 13, 14 }
  -- Puis les grilles créées pour les cercles (1/5, 1/7...).
  for i = PAT_POLISH.std_grids + 1, #PAT_GRIDS do GRID_ORDER[#GRID_ORDER + 1] = i end
  local grid_items, shown = {}, 1
  for i, gi in ipairs(GRID_ORDER) do
    local g = PAT_GRIDS[gi]
    grid_items[i] = { label = 'Grid: ' .. g.label,
                      tip = g.custom and ('One rhythm step = ' .. g.label .. ' (made by the rhythm generator to fit its circles).')
                            or ('One rhythm step = ' .. g.label .. (g.label:find('T') and ' (triplet)' or (g.label:find('%.') and ' (dotted)' or '')) .. ' note.') }
    if gi == p.grid then shown = i end
  end
  local gc, gpick = combo(ctx, '##grid', grid_items, shown, lw)
  local grid = GRID_ORDER[gpick] or p.grid
  if gc and grid ~= p.grid then
    -- Le rythme suit la grille (designer, 2026-11-16) : une note d'UN pas
    -- reste une note d'un pas -- subdivisée quand la grille s'affine (une
    -- piste pleine en 1/16 devient pleine en 1/32), fusionnée quand elle
    -- s'élargit ; une note plus longue garde sa durée.
    local ratio = PAT_GRIDS[p.grid].qn / PAT_GRIDS[grid].qn
    local steps = pattern_steps({ bars = p.bars, grid = grid }, psnap)
    local kept, taken = {}, {}
    local function put(st, len)
      if st >= 0 and st < steps and not taken[st] then
        len = clamp(len, 1, steps - st)
        kept[#kept + 1] = { step = st, len = len }
        for s = st, st + len - 1 do taken[s] = true end
      end
    end
    for _, r in ipairs(p.rhythm) do
      local st = math.floor(r.step * ratio + 0.5)
      if r.len == 1 then
        local parts = math.max(1, math.floor(ratio + 0.5))
        for k = 0, parts - 1 do put(st + k, 1) end
      else
        put(st, math.floor(r.len * ratio + 0.5))
      end
    end
    table.sort(kept, function(a, b) return a.step < b.step end)
    p.grid, p.rhythm, any_c, any_r = grid, kept, true, true
  end

  local range_items = {}
  for i, hm in ipairs(PAT_HARMONY) do range_items[i] = { label = 'Pool: ' .. hm.label, tip = hm.tip } end
  local rc, harmony = combo(ctx, '##harmony', range_items, pat.harmony, lw)
  tip(ctx, 'Which notes each step can pick from: the selected notes sounding in its bar (or block of bars). The bottom of the curve is the lowest of them, the top the highest; nothing else is added.')
  if rc then pat.harmony, any_c, any_r = harmony, true, true end

  local fc, fv = ImGui.Checkbox(ctx, 'Fill octaves', pat.fill_oct)
  tip(ctx, 'Fills the gaps of the pool with its own notes in other octaves, between its lowest and highest note: a spread voicing (bass low, melody high) gets no hole in the middle, and arpeggios stay connected. The harmony does not change: no new note name is added.')
  if fc then
    pat.fill_oct, any_c, any_r = fv, true, true
    PAT_POLISH.ladder_opts.octaves = fv
  end

  local li = 1
  for i, o in ipairs(PAT_LEFTOVER) do if o.key == pat.leftover then li = i end end
  local lo_items = {}
  for i, o in ipairs(PAT_LEFTOVER) do lo_items[i] = { label = 'Leftovers: ' .. o.label, tip = o.tip } end
  local lc, ni = combo(ctx, '##leftover', lo_items, li, lw)
  tip(ctx, 'What happens to the notes of each window that the pattern does not play.')
  if lc then pat.leftover, any_c, any_r = PAT_LEFTOVER[ni].key, true, true end

  -- Polish : casser les répétitions.
  ImGui.Dummy(ctx, 0, 2)
  caption(ctx, 'Polish')
  ImGui.NewLine(ctx)
  local ri = 1
  for i, o in ipairs(PAT_POLISH.modes) do if o.key == pat.rep_mode then ri = i end end
  local rep_items = {}
  for i, o in ipairs(PAT_POLISH.modes) do rep_items[i] = { label = 'Repeats: ' .. o.label, tip = o.tip } end
  local max_w = 66
  local rpc, rpi = combo(ctx, '##repeats', rep_items, ri, lw - max_w - 4)
  tip(ctx, 'Breaks the runs of the same note (D D D D D D) that a slow curve gives on a small pool, without leaving the pool.')
  if rpc then pat.rep_mode, any_c, any_r = PAT_POLISH.modes[rpi].key, true, true end
  ImGui.SameLine(ctx, 0, 4)
  local rep_off = pat.rep_mode == 'keep'
  if rep_off then ImGui.BeginDisabled(ctx) end
  ImGui.SetNextItemWidth(ctx, max_w)
  local mc, mv = ImGui.SliderInt(ctx, '##repmax', pat.rep_max, 1, 8, 'max %d')
  tip(ctx, 'How many attacks of the same note in a row are allowed before the Polish steps in. 1: never twice the same note.')
  if mc then pat.rep_max, any_c = clamp(mv, 1, 8), true end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then any_r = true end
  if rep_off then ImGui.EndDisabled(ctx) end

  -- Restack : les accords d'origine peuvent revenir empilés.
  local rs, rsv = ImGui.Checkbox(ctx, 'Restack chords', pat.restack)
  tip(ctx, 'When the pattern plays a note that was part of a chord in the selection (notes starting together), the other notes of that chord are played with it again. Only chords that belong to the pool of that step.')
  if rs then pat.restack, any_c, any_r = rsv, true, true end
  if not pat.restack then ImGui.BeginDisabled(ctx) end
  local rl, rlv = ImGui.Checkbox(ctx, 'Only where##restacklocal', pat.restack_local)
  local only_w = ImGui.GetItemRectSize(ctx)
  tip(ctx, 'Restack only when the note falls in the same bar / beat / eighth note as the original chord. Elsewhere, the pattern plays single notes.')
  if rl then pat.restack_local, any_c, any_r = rlv, true, true end
  ImGui.SameLine(ctx, 0, 4)
  if not pat.restack_local and pat.restack then ImGui.BeginDisabled(ctx) end
  local ui_i = 1
  for i, o in ipairs(PAT_POLISH.units) do if o.key == pat.restack_unit then ui_i = i end end
  local uc, un = combo(ctx, '##restackunit', PAT_POLISH.units, ui_i, math.max(60, lw - only_w - 4))
  tip(ctx, 'Where the chord was: in the same bar, on the same beat, or on the same eighth note.')
  if uc then pat.restack_unit, any_c, any_r = PAT_POLISH.units[un].key, true, true end
  if not pat.restack_local and pat.restack then ImGui.EndDisabled(ctx) end
  if not pat.restack then ImGui.EndDisabled(ctx) end

  -- Learn : le rythme et le mouvement déjà écrits.
  if not enabled then ImGui.BeginDisabled(ctx) end
  if solid_button(ctx, 'Learn from selection##patlearn', lw, 0) and enabled then
    learn_pattern(psnap, p, pat.harmony)
    any_c, any_r = true, true
  end
  if not enabled then ImGui.EndDisabled(ctx) end
  tip(ctx, 'Reads the rhythm and the movement already written in the first window of the selection into pattern ' .. p.name .. '. Change them, and the new shape plays on every window with its own chords.')

  -- L'action.
  ImGui.Dummy(ctx, 0, 4)
  if not enabled then ImGui.BeginDisabled(ctx) end
  if solid_button(ctx, (pat.applied and 'Applied' or 'Apply') .. '##patapply', lw, 0, true) and enabled then
    if not pat.applied then hist_action(MARK_APPLY) end
    pat_apply()
    commit_undo(psnap.take, 'Apply note pattern')
  end
  tip(ctx, 'Plays the patterns on the selected notes, window by window: the curve moves on each window\'s own notes. Once applied, every edit updates the notes live.')
  local half = math.floor((lw - 4) / 2)
  if solid_button(ctx, 'Reset##pat', half, 0) and enabled and pat.applied then
    hist_action(MARK_RESET)
    pat_apply(true)
    commit_undo(psnap.take, 'Reset note pattern')
  end
  tip(ctx, 'Puts the original selected notes back.')
  ImGui.SameLine(ctx, 0, 4)
  if solid_button(ctx, 'Commit##pat', lw - half - 4, 0) and enabled then commit('pat') end
  tip(ctx, 'Keeps the result: the notes made become the new selection, and the next Apply works on them.')
  if not enabled then ImGui.EndDisabled(ctx) end
  ImGui.EndGroup(ctx)

  -- Colonne de droite : le mouvement, le rythme dessous, l'aide.
  ImGui.SameLine(ctx, 0, PANEL_GAP)
  ImGui.BeginGroup(ctx)
  local right_w = math.max(160, avail_w - lw - PANEL_GAP)
  local motion_h = math.max(60, avail_h - RHYTHM_H - 2 * frame_h - 3 * SPACING)
  local c, r = shape_bar(ctx, p, right_w)
  any_c, any_r = any_c or c, any_r or r
  c, r = motion_canvas(ctx, p, right_w, motion_h)
  any_c, any_r = any_c or c, any_r or r
  c, r = rhythm_lane(ctx, p, right_w, RHYTHM_H)
  any_c, any_r = any_c or c, any_r or r
  c, r = generator_button(ctx, p)
  any_c, any_r = any_c or c, any_r or r
  ImGui.SameLine(ctx, 0, SPACING)
  ImGui.AlignTextToFramePadding(ctx)
  text_coloured(ctx, P.faint, pat_edit == 'limits'
    and 'Near a limit: draw it (Shift straight, Ctrl flat, Alt move)  ·  Between: move both  ·  Double-click: reset'
    or PAT_HINT)
  ImGui.EndGroup(ctx)

  -- En direct une fois appliqué ; un point d'undo au relâchement.
  if any_c and enabled and pat.applied then pat_apply() end
  if any_r and enabled and pat.applied then commit_undo(psnap.take, 'Edit note pattern') end
  -- L'historique du pattern : au relâchement, et au premier passage.
  if any_r or not hist.last then hist_mark() end
end

-- Pour la fenêtre du pattern de vélocité : les mêmes cercles.
VPAT.circles_view, VPAT.combo, VPAT.presets, VPAT.SIZE = circles_view, combo, GEN_PRESETS, CIRCLE_SIZE

return pat_tab, pat_status, pat_undo
end)()

-- LA FENÊTRE DU PATTERN DE VÉLOCITÉ (style Custom) : les cercles en haut,
-- les réglages du cercle choisi, le cycle, puis la rangée de pas, à
-- dessiner à la main. Chaque changement passe au style Custom (et met
-- Amount à 100 % s'il était à 0, pour qu'on entende ce qu'on dessine).
-- Retourne changed, released.
-- PARTAGÉE avec le pattern rythmique des Envelopes (designer, 2026-11-21) :
-- `cfg` dit ce qui change d'un onglet à l'autre --
--   state  { open, sel }            la fenêtre et le cercle choisi
--   title, v                        le titre (avec ###id), le pattern
--   here()                          "4/4" : la signature de la sélection
--   marks()                         les places (0..1) à marquer, num, denom (option)
--   info(level)                     ce que vaut le pas survolé
--   on_change()                     après un changement
function VPAT.window(ctx, cfg)
  local S = cfg.state
  if not S.open then return false, false end
  local flags = (sym('WindowFlags_AlwaysAutoResize') or 0) | (sym('WindowFlags_NoCollapse') or 0)
  local visible, open = ImGui.Begin(ctx, cfg.title, true, flags)
  if open == false then S.open = false end
  if not visible then return false, false end
  local v = cfg.v
  local w = VPAT.SIZE
  local changed, released = false, false
  local function regen() VPAT.generate(v); changed = true end

  if VPAT.circles_view(ctx, v.circles, S) then regen(); released = true end
  ImGui.Dummy(ctx, 0, 4)
  ImGui.BeginGroup(ctx)
  local c = v.circles[S.sel]

  for i = 1, #v.circles do
    if i > 1 then ImGui.SameLine(ctx, 0, 4) end
    if solid_button(ctx, 'Circle ' .. i .. '##vpsel' .. i, 0, 0, i == S.sel) then S.sel = i end
    tip(ctx, 'Edit circle ' .. i .. ' (circle 1 is the outer one).')
  end
  if #v.circles > 1 then
    ImGui.SameLine(ctx, 0, 8)
    if ImGui.SmallButton(ctx, 'Delete##vpdel') then
      table.remove(v.circles, S.sel)
      S.sel = clamp(S.sel, 1, #v.circles)
      c = v.circles[S.sel]
      regen(); released = true
    end
    tip(ctx, 'Removes circle ' .. S.sel .. '.')
  end

  local function int_slider(label, key, lo, hi, tipt)
    ImGui.SetNextItemWidth(ctx, w - 70)
    local ch, x = ImGui.SliderInt(ctx, label .. '##vp' .. key, c[key], lo, hi, '%d')
    tip(ctx, tipt)
    if ch then
      c[key] = x
      c.pulses = clamp(c.pulses, 0, c.steps)
      c.rot = clamp(c.rot, 0, math.max(0, c.steps - 1))
      regen()
    end
    if ImGui.IsItemDeactivatedAfterEdit(ctx) then released = true end
  end
  int_slider('Pulse', 'pulses', 0, c.steps, 'How many accents on this circle.')
  int_slider('Step', 'steps', 1, 64, 'How many steps on this circle. Circles with different steps make cross-accents (3 against 4...).')
  int_slider('Rotation', 'rot', 0, math.max(0, c.steps - 1), 'Turns the accents of this circle clockwise, step by step.')
  ImGui.SetNextItemWidth(ctx, w - 70)
  local lc, lv = ImGui.SliderDouble(ctx, 'Weight##vplevel', (c.level or 1) * 100, 0, 100, '%.0f %%')
  tip(ctx, 'How much this circle\'s hits count. Each circle votes for the steps it hits: where every circle hits together, the accent (High); where only some do, in between; where none, Low (ghost notes).\nOne circle alone: its hits at High, the rest at Low.')
  if lc then c.level = clamp(lv / 100, 0, 1); regen() end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then released = true end

  local cc, ci = VPAT.combo(ctx, '##vpcycle', VPAT.CYCLES, v.cycle, w)
  tip(ctx, 'How long one turn of the circles lasts. The pattern repeats over the selection.')
  if cc then v.cycle = ci; changed, released = true, true end

  -- Les accents habituels : ceux de la signature de la sélection d'abord.
  local here = cfg.here()
  ImGui.SetNextItemWidth(ctx, w)
  if ImGui.BeginCombo(ctx, '##vpaccents', here and ('Accent patterns (' .. here .. ' first)...') or 'Accent patterns...') then
    local groups = {}
    for _, g in ipairs(VPAT.ACCENTS) do if g.sig == here then groups[#groups + 1] = g end end
    for _, g in ipairs(VPAT.ACCENTS) do if g.sig ~= here then groups[#groups + 1] = g end end
    for gi, g in ipairs(groups) do
      if gi > 1 then ImGui.Spacing(ctx) end
      text_coloured(ctx, g.sig == here and P.accent or P.muted, g.sig .. (g.sig == here and '  (the selection)' or ''))
      for i, it in ipairs(g.items) do
        if ImGui.Selectable(ctx, '   ' .. it[1] .. '##vpacc' .. g.sig .. i, false) then
          VPAT.apply_accents(v, it[2])
          changed, released = true, true
        end
        tip(ctx, it[3] .. '\nReplaces the steps (one bar); changing a circle rebuilds them from the circles.')
      end
    end
    ImGui.EndCombo(ctx)
  end
  tip(ctx, 'The usual accents of each time signature (waltz, jig, backbeat, aksak...). They replace the row of steps.')

  ImGui.SetNextItemWidth(ctx, w)
  if ImGui.BeginCombo(ctx, '##vppresets', 'Euclidean classics...') then
    for i, pr in ipairs(VPAT.presets) do
      if ImGui.Selectable(ctx, pr.label .. '##vppr' .. i, false) then
        v.circles = {}
        for j, t in ipairs(pr.c) do
          v.circles[j] = { pulses = t[1], steps = t[2], rot = t[3], level = 1.0 }
        end
        S.sel = 1
        regen(); released = true
      end
    end
    ImGui.EndCombo(ctx)
  end
  tip(ctx, 'Well-known Euclidean rhythms (Toussaint) as accents. They replace the circles.')

  -- LA RANGÉE DE PAS : une barre par pas, haute de son niveau. Glisser
  -- dessine ; clic droit : Low. Un cercle changé la régénère.
  ImGui.Dummy(ctx, 0, 2)
  local N = #v.levels
  local lh = 84
  ImGui.InvisibleButton(ctx, '##vpsteps', w, lh)
  local hovered, active = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  local x0, y0 = ImGui.GetItemRectMin(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  local cw = w / math.max(1, N)
  local mx, my = ImGui.GetMousePos(ctx)
  local function col_at(x) return clamp(math.floor((x - x0) / cw), 0, N - 1) + 1 end
  local function lvl_at(y) return clamp(1 - (y - y0 - 3) / (lh - 6), 0, 1) end
  if N > 0 and active and ImGui.IsMouseDown(ctx, 0) then
    -- Du point précédent à celui-ci : un geste rapide ne laisse pas de trou.
    local s, l = col_at(mx), lvl_at(my)
    local ps, pl = S.drag_s or s, S.drag_l or l
    local a, b = math.min(ps, s), math.max(ps, s)
    for i = a, b do
      local t = b > a and (i - ps) / (s - ps) or 1
      local x = pl + (l - pl) * t
      if math.abs(v.levels[i] - x) > 1e-4 then v.levels[i] = x; changed = true end
    end
    S.drag_s, S.drag_l = s, l
  else
    S.drag_s, S.drag_l = nil, nil
  end
  if ImGui.IsItemDeactivated(ctx) then released = true end
  if N > 0 and hovered and ImGui.IsMouseClicked(ctx, 1) then
    v.levels[col_at(mx)] = 0
    changed, released = true, true
  end

  ImGui.DrawList_AddRectFilled(dl, x0, y0, x0 + w, y0 + lh, P.bg)
  local hover_s = (N > 0 and hovered) and col_at(mx) or nil
  -- Les temps (quatre parts du cycle, quand elles tombent sur des pas).
  for i = 1, N - 1 do
    local strong = (i * 4) % N == 0
    if strong or cw >= 6 then
      local x = x0 + i * cw
      ImGui.DrawList_AddLine(dl, x, y0 + 1, x, y0 + lh - 1, strong and P.stroke_strong or P.stroke, 1.0)
    end
  end
  for i = 1, N do
    local lvl = v.levels[i]
    local bx1, bx2 = x0 + (i - 1) * cw + 1, x0 + i * cw - 1
    if bx2 - bx1 < 1 then bx2 = bx1 + 1 end
    local by = y0 + lh - 3 - (lh - 6) * lvl
    local col = i == hover_s and hover_of(P.accent) or with_alpha(P.accent, math.floor(0x70 + 0x8F * lvl))
    ImGui.DrawList_AddRectFilled(dl, bx1, by, bx2, y0 + lh - 3, col)
    ImGui.DrawList_AddLine(dl, bx1, by, bx2, by, P.text, 1.0)
  end
  -- Où tombent les notes sélectionnées dans le cycle : un trait en bas de
  -- la rangée (au milieu d'une colonne quand une note est pile sur son
  -- pas). On compte celles qui tombent entre deux pas.
  local off, total, num, denom = 0, 0, nil, nil
  local places = {}
  if cfg.marks then places, num, denom = cfg.marks() end
  if N > 0 then
    for _, pos in ipairs(places) do
      local x = pos * N
      local d = math.abs(x - math.floor(x + 0.5))
      total = total + 1
      if d > 0.2 then off = off + 1 end
      local px = x0 + ((x + 0.5) % N) * cw
      ImGui.DrawList_AddLine(dl, px, y0 + lh - 9, px, y0 + lh - 1, d > 0.2 and P.text or P.stroke_strong, 1.5)
    end
  end
  ImGui.DrawList_AddRect(dl, x0, y0, x0 + w, y0 + lh, P.stroke)

  -- Sous la rangée : le pas survolé et sa vélocité, ou le mode d'emploi.
  local cy = VPAT.CYCLES[v.cycle]
  local info
  if hover_s then
    info = string.format('Step %d / %d  ·  %s', hover_s, N, cfg.info(v.levels[hover_s]))
  else
    info = string.format('%d steps per %s  ·  drag: draw  ·  right-click: Low', N,
                         cy.beats and 'beat' or (cy.bars == 1 and 'bar' or (cy.bars .. ' bars')))
  end
  text_coloured(ctx, P.muted, info)

  -- Des notes entre les pas (16 pas sur une mesure de 6/8...) : elles
  -- prendraient le pas voisin, souvent vide. Le dire, et proposer les Steps
  -- de la mesure.
  if num and off > 0 and off * 4 >= total then
    local cands = VPAT.meter_steps(v, num)
    local list = {}
    for i, n in ipairs(cands) do list[i] = tostring(n) end
    ImGui.PushTextWrapPos(ctx, ImGui.GetCursorPosX(ctx) + w)
    text_coloured(ctx, P.text, string.format('%d of %d notes fall between the steps (light marks): they take the nearest step. '
      .. 'In %d/%d, use Steps of %s.', off, total, num, denom, table.concat(list, ', ')))
    ImGui.PopTextWrapPos(ctx)
    if solid_button(ctx, 'Fit to meter##vpfit', w, 0) then
      VPAT.fit_meter(v, num)
      changed, released = true, true
    end
    tip(ctx, 'Each circle goes to the nearest step count that follows the bar (' .. table.concat(list, ', ')
             .. '), its pulses and rotation scaled. The hand-drawn steps are regenerated.')
  end
  ImGui.EndGroup(ctx)
  ImGui.End(ctx)

  if changed then cfg.on_change() end
  return changed, released
end

-- Les deux usages de la fenêtre.
VPAT.VEL = {
  state = VPAT.ui, title = 'Velocity pattern###vel_pat_window', v = vparams.vpat,
  here = function()
    local first = vsnap and vsnap.notes[1]
    return first and (first.num .. '/' .. first.denom)
  end,
  marks = function()
    local out, num, denom = {}, nil, nil
    for _, note in ipairs(vsnap and vsnap.notes or {}) do
      out[#out + 1] = VPAT.pos(vparams.vpat, note)
      num, denom = num or note.num, denom or note.denom
    end
    return out, num, denom
  end,
  info = function(l) return string.format('velocity %d', math.floor(vparams.low + (vparams.high - vparams.low) * l + 0.5)) end,
  on_change = function()
    for i, st in ipairs(STYLES) do if st.custom then vparams.style = i end end
    if vparams.pattern == 0 then vparams.pattern = 1 end
  end,
}
VPAT.ENV = {
  state = VPAT.env_ui, title = 'Envelope pattern###env_pat_window', v = params.epat,
  here = function() return snap and snap.num and (snap.num .. '/' .. snap.denom) end,
  info = function(l)
    local g = params.ep_low + (params.ep_high - params.ep_low) * l
    return params.ep_mode == 'set' and string.format('value %d %%', math.floor(g * 100 + 0.5))
                                    or string.format('gain %d %%', math.floor(g * 100 + 0.5))
  end,
  -- Toucher au pattern l'entend tout de suite sur la lane affichée.
  on_change = function()
    if current_lane and (ep_amount[current_lane] or 0) == 0 then ep_amount[current_lane] = 1 end
  end,
}

local TABS = {
  { key = 'env', label = 'Envelopes', tip = 'The selected CC points: pressure, pitch bend, CC74...' },
  { key = 'vel', label = 'Velocity', tip = 'The velocities of the selected notes.' },
  { key = 'pat', label = 'Pattern', tip = 'Rebuild the selected notes into a rhythm: each pattern plays, by degree, the notes of each window.' },
}
local AUTO_LABEL = 'Auto channel'

local function header(ctx)
  for i, tab in ipairs(TABS) do
    if i > 1 then ImGui.SameLine(ctx, 0, 4) end
    if solid_button(ctx, tab.label .. '##tab', 0, 0, ui.tab == tab.key) then ui.tab = tab.key end
    tip(ctx, tab.tip)
  end
  ImGui.SameLine(ctx, 0, 14)
  ImGui.AlignTextToFramePadding(ctx)
  local status = ui.tab == 'env' and env_status() or (ui.tab == 'vel' and vel_status() or pat_status())
  text_coloured(ctx, P.muted, status)

  -- Auto channel, calé à droite.
  local sw = switch_width(ctx, AUTO_LABEL)
  local win_w = ImGui.GetWindowWidth(ctx)
  local status_end = ImGui.GetItemRectMax(ctx) - ImGui.GetWindowPos(ctx) + 14
  ImGui.SameLine(ctx, math.max(status_end, win_w - 14 - sw))
  local cy = ImGui.GetCursorPosY(ctx)
  ImGui.SetCursorPosY(ctx, cy + (ImGui.GetFrameHeight(ctx) - 16) * 0.5)
  if switch(ctx, '##auto', ui.auto_channel, AUTO_LABEL, HAS_SWS) then
    ui.auto_channel = not ui.auto_channel
    auto.last_channel, auto.last_time = -1, -math.huge
  end
  tip(ctx, 'When the mouse is over a CC lane of the MIDI editor, its channel filter follows the nearest MPE note.'
           .. (HAS_SWS and '' or '\nRequires the SWS extension.'))
end

-- La fenêtre garde le clavier quand elle a le focus : Ctrl+Z, Ctrl+Shift+Z
-- et Ctrl+Y sont rendus à l'undo de REAPER. La recapture qui suit (la take
-- a changé) remet faders et vue sur l'état restauré. Rien pendant un geste
-- en cours : son point d'undo n'existe pas encore.
local function undo_shortcuts(ctx)
  -- N'importe quelle fenêtre de l'outil (la principale, ou la fenêtre
  -- volante du générateur).
  local focus = sym('FocusedFlags_AnyWindow') or sym('FocusedFlags_RootAndChildWindows') or 0
  if not ImGui.IsWindowFocused(ctx, focus) or ImGui.IsAnyItemActive(ctx) then return end
  local mods = ImGui.GetKeyMods(ctx)
  if mods & ImGui.Mod_Ctrl == 0 then return end
  -- Dans l'onglet Pattern, d'abord l'historique du pattern (courbe,
  -- rythme...) ; vide : l'undo de REAPER.
  local in_pat = ui.tab == 'pat'
  local redo = nil
  if ImGui.IsKeyPressed(ctx, ImGui.Key_Z, false) then
    redo = mods & ImGui.Mod_Shift ~= 0
  elseif ImGui.IsKeyPressed(ctx, ImGui.Key_Y, false) then
    redo = true
  end
  if redo == nil then return end
  if in_pat and pat_undo(redo) then return end
  if redo then reaper.Undo_DoRedo2(0) else reaper.Undo_DoUndo2(0) end
end

local function loop()
  sync()
  if ui.auto_channel then auto_channel_tick() end

  local font_pushed = false
  if font then ImGui.PushFont(ctx, font, 12); font_pushed = true end
  local nc, nv = push_lists(ctx, COLOURS, STYLE_VARS)

  ImGui.SetNextWindowSize(ctx, 820, 400, ImGui.Cond_FirstUseEver)
  ImGui.SetNextWindowSizeConstraints(ctx, 560, 300, 10000, 10000)
  local flags = ImGui.WindowFlags_NoCollapse | ImGui.WindowFlags_NoScrollbar
              | ImGui.WindowFlags_NoScrollWithMouse
  local visible, open = ImGui.Begin(ctx, SCRIPT_NAME, true, flags)
  if visible then
    undo_shortcuts(ctx)
    header(ctx)
    ImGui.Dummy(ctx, 0, 2)
    local w, h = ImGui.GetContentRegionAvail(ctx)
    if ui.tab == 'env' then env_tab(ctx, w, h)
    elseif ui.tab == 'vel' then vel_tab(ctx, w, h)
    else pat_tab(ctx, w, h) end
    ImGui.End(ctx)
  end

  pop_lists(ctx, nc, nv)
  if font_pushed then ImGui.PopFont(ctx) end

  if open then reaper.defer(loop) end
end

reaper.defer(loop)
