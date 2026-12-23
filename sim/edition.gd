class_name Edition
extends RefCounted
## One project, two builds. The web demo is the export preset with the `demo` feature;
## `-- --demo` on the command line plays it from the editor or a desktop build.

static var forced := false ## Tests set this.


static func is_demo() -> bool:
	return forced or OS.has_feature("demo") or "--demo" in OS.get_cmdline_user_args()
