extends SceneTree

const Encounter = preload("res://game/labs/benchmark/encounter.gd")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
	return ok

func run() -> void:
	var ok := true
	for n in [100, 256, 1024, 3072]:
		var sim = Encounter.new(n)
		var companies := ceili(n / 100.0)
		var at_contact := -1
		var first_loss := -1
		var overlaps := 0
		var bridge_safe := true
		var finish_limit := 850 if n == 100 else 7800
		while sim.phase != 5 and sim.tick < finish_limit:
			sim.step()
			if sim.contact_at == sim.tick:
				at_contact = sim.deployed_companies
			if first_loss < 0 and sim.counts[0] < n/2:
				first_loss = sim.tick
			if n > 100 and sim.contact_at >= 0 and sim.deployed_companies < companies:
				for i in sim.half:
					if absf(sim.pos[i].x) <= 5.0:
						overlaps += 1
						bridge_safe = bridge_safe and absf(sim.pos[i].y) <= 1.2 and sim.alive(i)
		ok = check(sim.phase == 5 and sim.deployed_companies == companies, "relay did not finish %d by step %d" % [n, finish_limit]) and ok
		ok = check(sim.impact_at >= 0 and not sim.impact_ids.is_empty(), "missing breath event %d" % n) and ok
		ok = check(absf(sim.control) == 1, "missing capture %d" % n) and ok
		if n == 100:
			ok = check(sim.contact_at == 439 and sim.tick == 757, "100 baseline timing changed") and ok
		else:
			ok = check(at_contact > 0 and at_contact < companies and sim.contact_at < 800, "first contact still waits for all: %d" % n) and ok
			ok = check(overlaps > 0 and bridge_safe and first_loss >= sim.contact_at, "combat, alive bridge reserves or ordering failed: %d" % n) and ok
		print("RELAY total=%d contact=%d arrived_at_contact=%d/%d finish=%d bridge_overlap=%d impact=%d" % [n, sim.contact_at, at_contact, companies, sim.tick, overlaps, sim.impact_ids.size()])
	quit(0 if ok else 1)
