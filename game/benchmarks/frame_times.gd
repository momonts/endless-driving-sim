extends RefCounted

static func summarize(times: PackedFloat64Array) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for sample in sorted:
		total += sample
	var slow_count := maxi(1, ceili(sorted.size() * 0.01))
	var slow_total := 0.0
	for index in range(sorted.size() - slow_count, sorted.size()):
		slow_total += sorted[index]
	return {
		"frames": sorted.size(),
		"seconds": total / 1000.0,
		"average_fps": 1000.0 * sorted.size() / total,
		"median_ms": percentile(sorted, 0.50),
		"p95_ms": percentile(sorted, 0.95),
		"p99_ms": percentile(sorted, 0.99),
		"one_percent_low_fps": 1000.0 * slow_count / slow_total,
	}

static func percentile(sorted: PackedFloat64Array, fraction: float) -> float:
	return sorted[clampi(ceili(sorted.size() * fraction) - 1, 0, sorted.size() - 1)]
