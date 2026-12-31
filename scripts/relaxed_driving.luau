--!strict
-- ============================================================================
-- Relaxed Driving Hands (relaxed_driving.luau) v3.4.0
-- GTA VI 1.0.2.1 | VISE 1.2.2+ | Vodka Launcher
--
-- 100% animações originais nativas do jogo (zero UI, hot-reload em tempo real):
--   * Funciona em carros, caminhonetes, SUVs, vans, caminhões e ônibus
--     (exclui apenas motos, bicicletas, barcos, helicópteros, aviões e trens).
--   * Ao entrar como motorista, aplica imediatamente a pose nativa com o braço
--     esquerdo apoiado na janela (elbow_rest_arm_in = 0x2844980D) via
--     Ped Blackboard (0x8429818C -> scope 2, prioridade 5 + hold contínuo).
--   * Alterna suavemente entre elbow_rest_arm_in e elbow_rest_arm_out a cada
--     3,5 - 5,5 minutos, sem voltar para duas mãos.
--   * Funciona em 1ª e 3ª pessoa e com chuva (junto com relaxed_driving.asi
--     v3.1.0 que remove as 3 travas do motor).
--   * Mantém cigarro, bebida, comida, celular, combate, mira e ré nativos.
-- ============================================================================

if vise == nil or vise.native == nil or not vise.native.available() then
	return
end

local TAG = "[RelaxedDriving]"

local BB_KEY_BASE_VARIATION = 0x8429818C
local BB_PERSISTENT_FLAGS   = 0x8000

local HASH_ELBOW_IN  = 0x2844980D -- elbow_rest_arm_in  (braço apoiado na janela/porta)
local HASH_ELBOW_OUT = 0x351D4DB8 -- elbow_rest_arm_out (braço apoiado para fora da janela)

local HOLD_MIN_S = 210.0 -- 3,5 min
local HOLD_MAX_S = 330.0 -- 5,5 min

-- Exclui apenas veículos sem volante de carro/van/ônibus (motos, bikes, barcos, aéreos, trens)
local EXCLUDED_CLASSES: { [number]: boolean } = {
	[8]  = true, -- Motorcycle
	[13] = true, -- Cycle
	[14] = true, -- Boat
	[15] = true, -- Helicopter
	[16] = true, -- Plane
	[21] = true, -- Train
}

local function ncall(name: string, sig: string, ...: any): (boolean, any)
	return pcall(vise.native.call, name, sig, ...)
end

local function is_valid_handle(h: any): boolean
	return type(h) == "string" and #h == 16 and vise.native.handle_valid(h)
end

local function rand_range(lo: number, hi: number): number
	return lo + math.random() * (hi - lo)
end

local function get_player_ped(): string?
	local ok, ped = ncall("PLAYER::PLAYER_PED_ID", "->h")
	if ok and is_valid_handle(ped) then
		return ped
	end
	return nil
end

local function is_in_any_vehicle(ped: string): boolean
	local ok1, r1 = ncall("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false)
	if ok1 and type(r1) == "boolean" then return r1 end
	local ok2, r2 = ncall("PED::IS_PED_IN_ANY_VEHICLE", "h->b", ped)
	if ok2 and type(r2) == "boolean" then return r2 end
	return false
end

local function get_driver_vehicle(ped: string): string?
	if not is_in_any_vehicle(ped) then
		return nil
	end
	local ok_v, veh = ncall("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if not ok_v or not is_valid_handle(veh) then
		ok_v, veh = ncall("PED::GET_VEHICLE_PED_IS_USING", "h->h", ped)
		if not ok_v or not is_valid_handle(veh) then
			return nil
		end
	end
	local ok_d, drv = ncall("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", veh, -1)
	if not ok_d or not is_valid_handle(drv) then
		ok_d, drv = ncall("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32,b->h", veh, -1, false)
	end
	if ok_d and is_valid_handle(drv) and drv ~= ped then
		return nil
	end
	local ok_c, cls = ncall("VEHICLE::GET_VEHICLE_CLASS", "h->i32", veh)
	if ok_c and type(cls) == "number" and EXCLUDED_CLASSES[cls] then
		return nil
	end
	return veh
end

local function is_hand_busy_or_blocked(ped: string, veh: string): boolean
	local ok_dead, dead = ncall("ENTITY::IS_ENTITY_DEAD", "h,b->b", ped, false)
	if ok_dead and dead == true then return true end

	local ok_db, db = ncall("PED::IS_PED_DOING_DRIVEBY", "h->b", ped)
	if ok_db and db == true then return true end

	local ok_aim, aim = ncall("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", 0)
	if ok_aim and aim == true then return true end

	local ok_sh, sh = ncall("PED::IS_PED_SHOOTING", "h->b", ped)
	if ok_sh and sh == true then return true end

	local ok_ph, ph = ncall("PED::IS_PED_RUNNING_MOBILE_PHONE_TASK", "h->b", ped)
	if ok_ph and ph == true then return true end

	local ok_w, water = ncall("ENTITY::IS_ENTITY_IN_WATER", "h->b", veh)
	if ok_w and water == true then return true end

	return false
end

local function set_native_variation(ped: string, hash: number): (boolean, any)
	return ncall("PED::_SET_PED_BLACKBOARD_HASH", "h,u32,u32,i32->", ped, BB_KEY_BASE_VARIATION, hash, BB_PERSISTENT_FLAGS)
end

local function clear_native_variation(ped: string)
	ncall("PED::_REMOVE_PED_BLACKBOARD_HASH", "h,u32->", ped, BB_KEY_BASE_VARIATION)
end

local active_ped: string? = nil
local active_hash: number? = nil
local last_hash: number? = nil
local hold_remaining_s: number = 0.0
local refresh_accum_s: number = 0.0

local function pick_next_hash(is_initial: boolean): number
	if is_initial then
		return HASH_ELBOW_IN
	end
	if last_hash == HASH_ELBOW_IN then
		return HASH_ELBOW_OUT
	end
	return HASH_ELBOW_IN
end

local function stop_pose(ped: string?)
	if active_hash ~= nil and ped ~= nil and is_valid_handle(ped) then
		clear_native_variation(ped)
	end
	active_hash = nil
	hold_remaining_s = 0.0
	refresh_accum_s = 0.0
end

vise.on_tick(function(dt: number)
	if dt <= 0 or dt > 0.5 then
		dt = 0.016
	end

	local ped = get_player_ped()
	if ped == nil then
		if active_ped ~= nil then
			stop_pose(active_ped)
			active_ped = nil
		end
		return
	end

	if active_ped ~= nil and active_ped ~= ped then
		stop_pose(active_ped)
	end
	active_ped = ped

	local veh = get_driver_vehicle(ped)
	if veh == nil or is_hand_busy_or_blocked(ped, veh) then
		if active_hash ~= nil then
			stop_pose(ped)
		end
		return
	end

	if active_hash ~= nil then
		hold_remaining_s -= dt
		refresh_accum_s += dt
		if hold_remaining_s <= 0.0 then
			local chosen = pick_next_hash(false)
			active_hash = chosen
			last_hash = chosen
			hold_remaining_s = rand_range(HOLD_MIN_S, HOLD_MAX_S)
			refresh_accum_s = 0.0
			set_native_variation(ped, chosen)
		elseif refresh_accum_s >= 0.5 then
			refresh_accum_s = 0.0
			set_native_variation(ped, active_hash)
		end
	else
		local chosen = pick_next_hash(true)
		active_hash = chosen
		last_hash = chosen
		hold_remaining_s = rand_range(HOLD_MIN_S, HOLD_MAX_S)
		refresh_accum_s = 0.0
		set_native_variation(ped, chosen)
	end
end)

vise.on_unload(function(_reason: string)
	if active_ped ~= nil and is_valid_handle(active_ped) then
		clear_native_variation(active_ped)
	end
	active_hash = nil
	active_ped = nil
end)

vise.log(TAG .. " v3.4.0 carregado (carros/vans/onibus, 100% braço na janela via blackboard nativo).")
