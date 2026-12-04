extends RefCounted

const Encounter = preload("res://game/labs/benchmark/encounter.gd")
const FRAMES = 36
const WARM = 4
const LIMIT = 100000
var out_dir = "user://BattleBenchmark"
var failed = false
var samples: FileAccess
var outcomes: FileAccess
var field
var device = ""
var qa = false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func csv(file: FileAccess, row: Array):
	var strings = PackedStringArray()
	for value in row:
		strings.append(str(value))
	file.store_csv_line(strings)

func checkpoints(model):
	var starts = []
	var seen = PackedByteArray()
	seen.resize(model.half)
	var deployed = 0
	var first_cross = -1
	var positions_valid = true
	var at_contact = -1
	var last_deploy = -1
	var bridge_combat_steps = 0
	var recorded_arrivals = PackedByteArray()
	recorded_arrivals.resize(model.company_total)
	while model.phase != 5 and model.tick < LIMIT:
		if model.tick == 6:
			starts.append(model.snapshot())
		var company_before = model.company
		var begin = company_before*50
		var end = mini(begin+50,model.half)
		model.step()
		if model.relay:
			var bridge_busy = false
			var lanes = [{},{}]
			for base in model.relay_moved:
				if base >= model.half:
					continue
				var wave = floori(base/50.0)
				var arrival = model.company_arrived[wave] and not recorded_arrivals[wave]
				for i in range(base,mini(base+50,model.half)):
					var p: Vector2 = model.pos[i]
					if absf(p.x) <= 5.0:
						bridge_busy = true
						seen[i] = 1
						positions_valid = positions_valid and absf(p.y) <= 1.2 and model.alive(i)
						# The fixed lanes and longitudinal cells catch accidental overlap.
						var lane = int(p.y > 0.0)
						var cell = floori(p.x/0.4)
						positions_valid = positions_valid and not lanes[lane].has(cell)
						lanes[lane][cell] = true
						if first_cross < 0:
							first_cross = model.tick
					if arrival:
						var target: Vector2 = model.route[3]+model.slot(i,false)
						positions_valid = positions_valid and p.distance_to(target)<0.05 and p.x>5
						deployed += 1
				if arrival:
					recorded_arrivals[wave] = 1
					last_deploy = model.tick
			if bridge_busy and model.contact_at >= 0 and deployed < model.half:
				bridge_combat_steps += 1
		elif model.phase < 4 or deployed < model.half:
			for i in range(begin,end):
				var p: Vector2 = model.pos[i]
				if abs(p.x) <= 5.0:
					seen[i] = 1
					positions_valid = positions_valid and abs(p.y) <= 1.35
					if first_cross < 0:
						first_cross = model.tick
			if model.deployed_companies*50 > deployed:
				for i in range(begin,end):
					var target: Vector2 = model.route[3]+model.slot(i,false)
					positions_valid = positions_valid and model.pos[i].distance_to(target)<0.05 and model.pos[i].x>5
				deployed = end
				last_deploy = model.tick
		if model.tick == first_cross and starts.size() == 1:
			starts.append(model.snapshot())
		if model.tick == model.contact_at:
			at_contact = model.deployed_companies
			starts.append(model.snapshot())
		if model.tick%240 == 0:
			field.hud.text = "生成可重复回放　%d 人　第 %d 队　步 %d" % [model.half*2,model.company+1,model.tick]
			await field.get_tree().process_frame
	var valid = starts.size()==3 and seen.count(1)==model.half and deployed==model.half and positions_valid and model.phase==5 and abs(model.control)==1 and not model.impact_ids.is_empty()
	if model.relay:
		valid = valid and at_contact > 0 and at_contact < model.company_total and model.contact_at < last_deploy and bridge_combat_steps > 0
	check(valid,"Incomplete encounter %d" % (model.half*2))
	csv(outcomes,[model.half*2,model.SEED,model.tick,first_cross,seen.count(1),deployed,model.deployed_companies,model.contact_at,model.impact_at,model.impact_ids.size(),str(Array(model.impact_ids)),model.counts[0],model.counts[1],model.control,valid,at_contact,last_deploy,bridge_combat_steps])
	return starts

func display_state(s):
	# Apply recorded display data only. Replay never executes game rules.
	for key in ["pos","counts","phase","company","settled","tick","impact_at","impact_ids","aim_z","control","deployed_companies","relay_moved","company_living","company_arrived","contact_at"]:
		field.sim.set(key,s[key])

func measure(start_state, frames, tier, segment):
	field.sim.restore(start_state)
	field.reset_drawing()
	field.shot = segment
	field.shot_menu.select(segment)
	field.set_level(tier)
	if field.total == 100:
		for i in field.sim.pos.size():
			var body = field.squad.bodies[i]
			if field.sim.alive(i):
				body.collision_layer = field.squad.SOLDIER_LAYER
				body.collision_mask = 1
	var sums = PackedFloat64Array()
	sums.resize(9)
	var frame_times = []
	var counts_submitted = 0
	for i in frames.size():
		var model = field.sim
		var start = Time.get_ticks_usec()
		var old_company = model.company
		var old_phase = model.phase
		var old_settled = model.settled
		var apply_us = 0
		if tier == 0:
			display_state(frames[i])
			apply_us = Time.get_ticks_usec()-start
		else:
			model.step()
		field.mark_motion(old_company,old_settled,old_phase)
		var sync_start = Time.get_ticks_usec()
		if field.total == 100:
			field.strategy.sync_bodies(field.squad)
		var sync_us = Time.get_ticks_usec()-sync_start
		field.visual_step()
		var cpu = Time.get_ticks_usec()-start
		var ref = frames[i]
		check(model.pos == ref.pos and model.counts == ref.counts and model.impact_ids == ref.impact_ids and model.control == ref.control and model.company_living == ref.company_living,"Segment diverged %d/%d/%d" % [field.total,tier,i])
		field.hud.text = "%d 人　%s　%s　步 %d　蓝 %d · 红 %d　龙息命中 %d" % [field.total,field.SHOTS[segment],field.LEVELS[tier],model.tick,model.counts[0],model.counts[1],model.impact_ids.size()]
		await field.get_tree().process_frame
		var wall = Time.get_ticks_usec()-start
		if i >= WARM:
			var vals = [apply_us,model.formation_us if tier else 0,model.combat_us if tier else 0,model.event_us if tier else 0,sync_us,field.submit_us,field.camera_us,field.effects_us,cpu]
			for k in vals.size():
				sums[k] += vals[k]
			counts_submitted += field.submitted
			frame_times.append(wall)
		if qa and field.total == 100 and tier==2 and i==18:
			await RenderingServer.frame_post_draw
			field.get_viewport().get_texture().get_image().save_png(out_dir.path_join("qa_%d.png"%segment))
	var n = frames.size()-WARM
	var row = [device,field.total,segment,tier,start_state.tick+WARM+1,field.sim.tick,n]
	for x in sums:
		row.append("%.3f"%(x/n))
	frame_times.sort()
	row.append(frame_times[ceili(n*0.95)-1])
	row.append(counts_submitted)
	row.append(field.sim.impact_ids.size())
	row.append(field.sim.counts[0])
	row.append(field.sim.counts[1])
	csv(samples,row)
	samples.flush()

func run(scene) -> bool:
	field = scene
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	qa = "--qa" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	device = "headless" if DisplayServer.get_name()=="headless" else RenderingServer.get_video_adapter_name()
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir)) != OK:
		field.matrix_note = "无法创建 CSV 目录"
		return false
	samples = FileAccess.open(out_dir.path_join("matrix.csv"),FileAccess.WRITE)
	outcomes = FileAccess.open(out_dir.path_join("battles.csv"),FileAccess.WRITE)
	if not samples or not outcomes:
		return false
	csv(samples,["device","total","shot","layer","from_tick","to_tick","samples","replay_apply_us","formation_us","combat_us","breath_us","pool_sync_us","submit_us","camera_us","fx_us","script_us","loop_p95_us","instance_writes","hit_targets","blue","red"])
	csv(outcomes,["total","seed","ticks","first_bridge","crossed","deployed","companies","contact_tick","breath_tick","hits","target_ids","blue","red","control","pass","companies_at_contact","last_deploy_tick","bridge_combat_steps"])
	for n in field.SIZES:
		field.total = n
		field.bar.get_child(2).select(field.SIZES.find(n))
		field.restart()
		var model = Encounter.new(n)
		var starts = await checkpoints(model)
		if failed:
			break
		for segment in starts.size():
			model.restore(starts[segment])
			var frames = []
			for i in FRAMES:
				model.step()
				frames.append(model.snapshot())
			for layer in 3:
				await measure(starts[segment],frames,layer,segment)
		print("BENCH total=",n," passed=",not failed)
	samples.close()
	outcomes.close()
	field.matrix_note = ("完成 " if not failed else "失败 ")+ProjectSettings.globalize_path(out_dir)
	print(field.matrix_note)
	return not failed
