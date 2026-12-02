class_name Song
extends RefCounted
## A loaded memon file: song metadata plus one Chart per difficulty.

const STANDARD_ORDER: Array[String] = ["BSC", "ADV", "HARD", "EXT"]

var title := ""
var artist := ""
var audio_path := ""     ## resolved path, or "" when the file names no audio
var jacket_path := ""
var source_path := ""
var charts := {}         ## difficulty name -> Chart


## BSC, ADV, EXT first (memon convention, S13), then any others alphabetically.
func difficulty_names() -> Array[String]:
	var out: Array[String] = []
	for d in STANDARD_ORDER:
		if charts.has(d):
			out.append(d)
	var rest: Array[String] = []
	for d in charts.keys():
		if not STANDARD_ORDER.has(d):
			rest.append(d)
	rest.sort()
	out.append_array(rest)
	return out
