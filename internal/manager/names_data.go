package manager

import "strings"

// The tables of the built-in names.
//
// First names are names that people really have, from many languages and regions. They are written the way
// their owners write them in plain letters, so that a voice can say them and speech recognition can hear them.
// Surnames and titles make a joke about software, never about a person: nothing here may play on
// gender, origin, faith, age or body, alone or next to any first name and any pronouns. "Maybeso" or "Provisional"
// is a joke about research until it stands behind they/them, and "Falsepass" one about tests until it stands
// behind somebody who is trans. A word that has another meaning about people somewhere, or that sounds like a
// remark behind a name, does not go in. TestTables keeps a list.

// peoples are the first names by where they are at home, so that anybody can see who is missing. Many are at home in
// more than one place. Those under they are used by people of any gender.
var peoples = []struct{ region, she, he, they string }{
	{"West Africa",
		"Adaeze Amara Chioma Esi Ifeoma Ngozi Yetunde Hadiza Abena Folasade Aminata",
		"Abdullahi Adebayo Amadou Chidi Emeka Kofi Kwame Nnamdi Olumide Ousmane",
		"Temitope Ayo Seun"},
	{"East and Southern Africa",
		"Bongiwe Nomvula Thandiwe Wangari Wanjiru Zuri Meseret Achieng",
		"Bakari Kamau Sipho Thabo Tekle Otieno",
		"Imani Itumeleng Kagiso Tendai"},
	{"North Africa and the Arab world",
		"Aisha Amina Dalia Farida Fatima Jamila Khadija Mariam Nadia Rania Sadia Yara Yasmin Zainab Samira",
		"Ahmed Faisal Hamid Ibrahim Idris Jamal Karim Omar Samir Tariq Yusuf Murad",
		"Amal Noor Ihsan Sabah"},
	{"Iran, Turkey and Central Asia",
		"Aylin Elif Emine Gulnara Laleh Nasrin Nilufar Parisa Roxana Shirin",
		"Farhad Mehmet Emre Kaveh Rustam",
		"Deniz Umut Derya"},
	{"South Asia and Tibet",
		"Ananya Kavita Nandini Padma Priya Lakshmi Chandra Rukmini Tahmina Nimali",
		"Arjun Nikhil Rajesh Ravi Vikram Imran Sanjay",
		"Kiran Tenzin Harpreet Simran Pema"},
	{"China",
		"Mei Lihua Jiaying Xiulan Yuting Qiaolin",
		"Weiming Haoran Zhiqiang Jianyu Guowei",
		"Jian Shan Wen Yun Zhen"},
	{"Japan",
		"Aiko Hana Keiko Naoko Haruka Emi",
		"Haruto Hiroshi Jiro Kaito Takumi",
		"Akira Hikaru Nao Ren Yuki"},
	{"Korea",
		"Eun-ji Seo-yeon Ha-eun Soo-jin Yuna",
		"Min-jun Dong-hyun Sung-ho",
		"Ji-woo Haneul"},
	{"Vietnam",
		"Linh Tuyet Huong Thuy",
		"Minh Quang Tuan",
		"Khanh"},
	{"Thailand, Burma and Cambodia",
		"Malee Kanya Thiri Sophea",
		"Somchai Niran Anan",
		"Dara Sopheap"},
	{"Indonesia, Malaysia and the Philippines",
		"Dewi Putri Siti Tala Ligaya Nurul",
		"Budi Agus Bayu Rizal",
		"Dian Eka"},
	{"The Pacific",
		"Anahera Hinemoa Aroha Leilani Malia Mahina Sina",
		"Tama Tevita Wiremu Keoni Sione",
		"Kai Makana Manu Kalani"},
	{"Spain, Portugal and Latin America",
		"Alejandra Beatriz Camila Isabel Joana Leticia Lucia Marisol Paloma Rosa Soledad Valentina Xiomara Ximena Dolores Noemi Maite",
		"Carlos Diego Eduardo Enrique Javier Mateo Miguel Pedro Rafael Ruben Santiago Tiago Tomas",
		"Nico Cruz Guadalupe Alexis"},
	{"First peoples of the Americas",
		"Citlali Itzel Nayeli",
		"Amaru Inti",
		"Illari"},
	{"African American and Caribbean",
		"Keisha Latoya Shanice Aaliyah",
		"Desmond Marlon Jermaine",
		"Amari"},
	{"Eastern Europe, the Baltic and the Caucasus",
		"Danuta Irina Jelena Kalina Katarzyna Magdalena Milena Oksana Olga Petra Ruta Svetlana Zofia Daiva Vesna",
		"Andrei Anton Bogdan Davit Dmitri Goran Ivan Nikolai Pavel Sergei Stefan Viktor Zoran",
		"Sasha Vanja Zhenya"},
	{"Northern Europe, Germany and the Netherlands",
		"Anneke Astrid Freya Ingrid Signe Solveig Maren Ilse Sunniva",
		"Anders Lars Leif Magnus Mikael Joost",
		"Eike Mika Kim"},
	{"France, Italy, Greece and Romania",
		"Chiara Ginevra Odile Marguerite Eleni Ioana",
		"Giorgio Luca Thierry Nikos",
		"Jules Lou Dominique"},
	{"Ireland, Scotland and Wales",
		"Siobhan Anwen Bronwyn Niamh",
		"Fergus Gwilym Cormac",
		"Morgan Shay Rory"},
	{"Hebrew",
		"Ayelet Tamar Shira Yael",
		"Eitan Boaz",
		"Ariel Ezra Lior Noa"},
	{"English",
		"Ruth Philippa Harriet Josephine Eleanor Beverley",
		"Daniel Hugo Oscar Frederick Walter",
		"Alex Charlie Jordan Kit Max Quinn Robin Rowan Sam Taylor"},
}

// firstNames are the same names by pronouns.
var firstNames = func() map[string][]string {
	all := map[string][]string{}
	for _, p := range peoples {
		all["she/her"] = append(all["she/her"], strings.Fields(p.she)...)
		all["he/him"] = append(all["he/him"], strings.Fields(p.he)...)
		all["they/them"] = append(all["they/them"], strings.Fields(p.they)...)
	}
	return all
}()

// job is a line of work: the words that give it away, and what its people are called.
type job struct {
	id string
	// words are in the order of how sure they are: the first group counts double.
	sure, words []string
	surnames    []string
	titles      []string
}

// jobs are in the order in which they win a tie.
var jobs = []job{
	{"tests",
		[]string{"test", "tests", "tester", "testing", "qa", "e2e", "flaky", "coverage", "unittest", "pytest", "jest", "playwright", "vitest", "smoke"},
		[]string{"spec", "specs", "assert", "regression", "fixture", "fixtures", "mock", "mocks", "fuzz", "fuzzing", "verify", "suite"},
		[]string{"Greenlight", "Greenbar", "Flakewell", "Redgreen", "Assertwood", "Stubbs", "Fixture", "Coverdale", "Edgecase", "Rerunwell", "Oncemore", "Snapshot", "Quickcheck", "Onlylocal", "Skipley"},
		[]string{"Keeper of Flaky Tests", "Warden of the Green Bar", "Registrar of Regressions", "Curator of Edge Cases", "Director of Trying It Again", "Inspector of Things That Passed Locally", "Coverage Cartographer", "Chief Doubter, Assertions Desk", "Custodian of the Fixtures", "Second Run, Same Result"}},
	{"review",
		[]string{"review", "reviewer", "reviewing", "reviews", "critic", "judge", "codereview"},
		[]string{"nit", "nits", "feedback", "approve", "comments", "audit", "lint", "linter", "check", "checker"},
		[]string{"Nitpick", "Diffley", "Squashmore", "Lintley", "Readmore", "Whytho", "Trailingspace", "Mergewell", "Suggestwell", "Requestchanges", "Resolveby", "Overlook"},
		[]string{"Second Reader, Nits and Semicolons", "Keeper of the Red Pen", "Requester of Small Changes", "Assessor of Large Diffs", "Commissioner of Just One More Thing", "Reader of the Whole Pull Request", "Arbiter of Tabs and Spaces", "Bearer of Optional Remarks", "Examiner of Variable Names", "Notary of Looks Good to Me"}},
	{"security",
		[]string{"security", "sec", "vuln", "vulnerability", "pentest", "cve", "auth", "oauth", "secrets", "threat", "redteam", "crypto"},
		[]string{"token", "tokens", "permission", "permissions", "encrypt", "encryption", "sandbox", "xss", "csrf", "login", "password", "hardening", "exploit"},
		[]string{"Saltworth", "Hashwell", "Keychain", "Patchwell", "Zeroday", "Rotakey", "Cipherly", "Signwell", "Trustwell", "Sanitizer", "Leastgrant", "Noreply", "Strongbox", "Allowlist", "Passphrase", "Certwright"},
		[]string{"Keeper of the Rotated Keys", "Warden of Least Privilege", "Clerk of Declined Permissions", "Registrar of Known Vulnerabilities", "Reader of Other People's Input", "Custodian of the Salt", "Inspector of Unlocked Doors", "Director of Assume the Worst", "Officer for Secrets Found in Git", "Sceptic in Residence"}},
	{"deploy",
		[]string{"deploy", "deployment", "release", "releases", "ship", "shipping", "rollout", "rollback", "publish", "canary"},
		[]string{"prod", "production", "staging", "launch", "version", "changelog", "hotfix", "tag"},
		[]string{"Rollback", "Canary", "Bluegreen", "Shipwright", "Dryrun", "Stagehand", "Rollout", "Freezewell", "Flagworth", "Cutover", "Shipley", "Prodworthy", "Goodtogo", "Holdfast", "Taggart"},
		[]string{"Warden of the Rollback Lever", "Keeper of the Release Train", "Officer of the Release Freeze", "Switcher of Blue and Green", "Dispatcher, Canary Wing", "Holder of the Second Key", "Announcer of Scheduled Maintenance", "Harbour Pilot, Production", "Steward of the Feature Flags", "Clerk of What Went Out When"}},
	{"build",
		[]string{"ci", "build", "builds", "builder", "pipeline", "pipelines", "bazel", "makefile", "compile", "compiler", "packaging"},
		[]string{"cache", "dependency", "dependencies", "deps", "bundle", "bundler", "webpack", "vite", "gradle", "cmake", "artifact", "artifacts", "linker", "monorepo", "upgrade"},
		[]string{"Makefile", "Cachehit", "Artifact", "Linkwright", "Greenbuild", "Lockfile", "Dependable", "Semver", "Incremental", "Pipewright", "Cleanbuild", "Matrixby", "Warnings", "Toolchain", "Nightly", "Monorepo"},
		[]string{"Keeper of the Build Cache", "Reader of the Whole Log", "Chief Builder, Incremental", "Curator of the Lockfile", "Superintendent of Warnings", "Engineer of the Nightly", "Negotiator with Dependencies", "Restarter of Stuck Jobs", "Clerk of Works, Pipeline Hall", "Conductor of the Matrix"}},
	{"infra",
		[]string{"infra", "infrastructure", "devops", "ops", "sre", "terraform", "kubernetes", "k8s", "docker", "cluster", "helm", "ansible", "nix"},
		[]string{"server", "servers", "cloud", "aws", "gcp", "azure", "network", "dns", "proxy", "nginx", "monitoring", "alerts", "uptime", "container", "containers", "linux", "vm"},
		[]string{"Uptime", "Loadwell", "Clusterfield", "Proxmire", "Failover", "Subnet", "Yamlton", "Cronwell", "Sockett", "Rackham", "Portwell", "Runbook", "Gateway", "Pingwell", "Healthcheck", "Statefile", "Daemonly"},
		[]string{"Keeper of the Uptime", "Steward of Four Nines", "Answerer of the Pager", "Untangler of Unlabelled Cables", "Warden of the Load Balancer", "Author of the Runbook", "Surveyor, Cluster Field", "Surveyor of Subnets", "Reader of Yellow Dashboards", "Custodian of It Was DNS"}},
	{"data",
		[]string{"data", "database", "db", "sql", "postgres", "mysql", "sqlite", "analytics", "etl", "warehouse", "migration", "migrations", "schema", "dbt"},
		[]string{"query", "queries", "table", "tables", "index", "csv", "metrics", "report", "reports", "import", "export", "backfill", "redis", "kafka"},
		[]string{"Joinwell", "Nullable", "Outerjoin", "Indexley", "Schemaker", "Tablefield", "Rowley", "Selectstar", "Groupby", "Querywell", "Backfill", "Normalform", "Rowlock", "Columnby", "Rowcount"},
		[]string{"Keeper of the Tables", "Registrar of Nulls", "Warden of the Slow Query", "Archivist of Every Migration", "Director of Outer Joins", "Curator of the Third Normal Form", "Clerk of the Backfill", "Teller of Rows", "Surveyor of Missing Indexes", "Custodian of the Last Good Backup"}},
	{"ml",
		[]string{"ml", "ai", "llm", "model", "training", "train", "inference", "embedding", "embeddings", "prompt", "prompts", "eval", "evals", "rag", "finetune"},
		[]string{"dataset", "tokenizer", "gpu", "cuda", "pytorch", "tensorflow", "neural", "classifier", "notebook"},
		[]string{"Gradient", "Tensorby", "Softmax", "Lossworth", "Embedding", "Promptwell", "Logitwell", "Converge", "Checkpoint", "Sampler", "Holdout", "Labelwell", "Batchley", "Temperature"},
		[]string{"Watcher of the Loss Curve", "Keeper of the Held-Out Set", "Tuner of One More Parameter", "Curator of Labels", "Steward of the Evals", "Keeper of the Context Window", "Superintendent of Epochs", "Clerk of Plausible Answers", "Warden of the Checkpoints", "Reader of Benchmarks, With Salt"}},
	{"mobile",
		[]string{"mobile", "ios", "android", "swift", "swiftui", "kotlin", "flutter", "reactnative", "iphone"},
		[]string{"app", "apps", "phone", "tablet", "push", "store", "xcode"},
		[]string{"Notchwell", "Pushnote", "Rotateby", "Pocketwell", "Tapwell", "Splashscreen", "Offlinefirst", "Badgeworth", "Deeplink", "Permissionby"},
		[]string{"Keeper of the Small Screen", "Clerk of Store Review", "Warden of the Safe Area", "Director of Both Orientations", "Steward of the Last Two Percent", "Surveyor of Notches", "Officer for Push, Sparingly", "Curator of Offline Mode"}},
	{"design",
		[]string{"design", "designer", "ux", "figma", "brand", "logo", "wireframe", "mockup", "typography"},
		[]string{"layout", "theme", "colour", "color", "palette", "icon", "icons", "illustration", "style", "accessibility", "a11y"},
		[]string{"Kerning", "Mockup", "Palette", "Wireframe", "Dropshadow", "Gridley", "Fourpixel", "Contrast", "Hexcode", "Moodboard", "Baseline", "Loremby", "Alignwell", "Nudgeleft"},
		[]string{"Keeper of the Margins", "Mover of Things Two Pixels Left", "Warden of the Eight-Point Grid", "Curator of the Corner Radius", "Registrar of Nearly Identical Greys", "Advocate for Contrast", "Custodian of the Type Scale", "Defender of the Empty State", "Clerk of Final Final Version Three", "Director of One Button, Not Two"}},
	{"frontend",
		[]string{"frontend", "ui", "react", "vue", "svelte", "angular", "css", "html", "web", "website", "nextjs", "tailwind", "tui"},
		[]string{"component", "components", "page", "pages", "browser", "button", "form", "dashboard", "client", "js", "ts", "typescript", "javascript", "screen"},
		[]string{"Flexbox", "Zindex", "Pixelby", "Divwell", "Centerfield", "Hoverton", "Viewport", "Marginley", "Breakpoint", "Rerender", "Propdrill", "Hydrate", "Fontaine", "Clickwell", "Stateful"},
		[]string{"Keeper of the Centred Div", "Warden of the Z-Index", "Hydrologist, Client Side", "Superintendent of Re-Renders", "Surveyor of Viewports", "Custodian of the Loading Spinner", "Clerk of Hover States", "Director of It Works in My Browser", "Steward of the Component Shelf", "Inspector of Margins"}},
	{"docs",
		[]string{"docs", "doc", "documentation", "readme", "writer", "writing", "docstring", "docstrings", "blog", "translate", "translation"},
		[]string{"guide", "tutorial", "manual", "wiki", "article", "text", "copy", "markdown", "changelog", "notes", "content", "editor"},
		[]string{"Readme", "Footnote", "Staleworth", "Docstring", "Seealso", "Glossary", "Verbatim", "Errata", "Preamble", "Longform", "Changelog", "Copydesk", "Hyperlink", "Tablewell", "Asterisk", "Paraphrase"},
		[]string{"Keeper of the Outdated Page", "Author of See Also", "Curator of Footnotes", "Registrar of Undocumented Behaviour", "Editor of the Readme, Ninth Edition", "Clerk of Broken Links", "Warden of the Oxford Comma", "Custodian of the Glossary", "Explainer of the Obvious, Thankfully", "Scribe to the Changelog"}},
	{"debug",
		[]string{"bug", "bugs", "bugfix", "debug", "debugger", "debugging", "fix", "fixer", "fixes", "hotfix", "crash", "triage", "incident"},
		[]string{"issue", "issues", "error", "errors", "broken", "trace", "stacktrace", "leak", "race", "repro", "fault", "panic"},
		[]string{"Heisenbug", "Stacktrace", "Breakpoint", "Offbyone", "Printline", "Rootcause", "Coredump", "Segfault", "Nullpointer", "Workaround", "Reprowell", "Backtrace", "Gotcha", "Bisectwell", "Loglevel"},
		[]string{"Keeper of the Stack Trace", "Investigator of Works on My Machine", "Coroner of Core Dumps", "Tracker of the Off-by-One", "Collector of Reproducible Cases", "Remover of Print Statements", "Officer for It Was the Cache", "Bisector of Histories", "Consultant, Impossible States", "Closer of Forgotten Tickets"}},
	{"perf",
		[]string{"perf", "performance", "benchmark", "benchmarks", "bench", "profiling", "profiler", "optimise", "optimize", "optimization", "latency"},
		[]string{"speed", "slow", "fast", "faster", "memory", "cpu", "throughput", "load"},
		[]string{"Memoize", "Cachemiss", "Latency", "Flamegraph", "Quicksort", "Nanosecond", "Lazyload", "Benchley", "Prefetch", "Zerocopy", "Inline", "Warmcache", "Branchwell"},
		[]string{"Keeper of the Flame Graph", "Saver of Milliseconds", "Warden of the Critical Path", "Assessor of the Slowest Request", "Collector of Unspent Cycles", "Auditor of Allocations", "Timekeeper, Ninety-Ninth Percentile", "Director of Measure It First"}},
	{"refactor",
		[]string{"refactor", "refactoring", "cleanup", "rewrite", "simplify", "tidy", "modernize", "modernise", "restructure"},
		[]string{"clean", "rename", "split", "extract", "debt", "dead", "port", "convert"},
		[]string{"Tidycommit", "Sweepwell", "Drywell", "Extractor", "Simplify", "Splitfile", "Onepass", "Abstract", "Lessismore", "Cleanslate", "Todoless", "Untangle", "Inlineby", "Movefile", "Nodiff"},
		[]string{"Sweeper of Unused Code", "Mover of Files, Meaning Unchanged", "Keeper of the To-Do List, Shrinking", "Untangler of Imports", "Finder of Better Function Names", "Gardener of Legacy Modules", "Curator of Smaller Functions", "Clerk of No Functional Change"}},
	{"research",
		[]string{"research", "researcher", "explore", "explorer", "investigate", "scout", "study", "survey", "paper", "papers", "spike"},
		[]string{"find", "search", "compare", "analysis", "analyse", "analyze", "learn", "read", "question", "prototype", "experiment"},
		[]string{"Citewell", "Hypothesis", "Rabbithole", "Priorart", "Crossref", "Furtherwork", "Tabhoard", "Sourceworth", "Marginalia", "Literature", "Etalia", "Footpath", "Caveat", "Appendix", "Fieldnotes"},
		[]string{"Reader of Everything, Citer of Some", "Keeper of Forty Open Tabs", "Surveyor of Prior Art", "Fellow, Department of It Depends", "Curator of Further Work", "Cartographer of Rabbit Holes", "Holder of the Open Question", "Collector of Primary Sources", "Clerk of Promising Leads", "Lecturer in Caveats"}},
	{"lead",
		[]string{"lead", "planner", "plan", "planning", "coordinator", "orchestrator", "manager", "pm", "architect", "boss", "supervisor", "roadmap"},
		[]string{"tasks", "backlog", "sprint", "ticket", "tickets", "organise", "organize", "strategy", "delegate", "crew", "conductor"},
		[]string{"Backlog", "Standup", "Roadmap", "Storypoint", "Kickoff", "Milestone", "Scopewell", "Timebox", "Unblocker", "Agenda", "Estimate", "Punctual", "Handover", "Prioritas", "Nextsteps", "Followup"},
		[]string{"Keeper of the Backlog", "Chair of the Short Meeting", "Estimator, Times Two", "Unblocker in Chief", "Steward of the Roadmap, Subject to Change", "Drawer of Boxes and Arrows", "Reader of Every Ticket", "Clerk of Next Steps", "Holder of the Bigger Picture", "Convener of the Fifteen-Minute Hour"}},
	{"game",
		[]string{"game", "godot", "unity", "unreal", "shader", "shaders", "gamedev", "3d", "render", "renderer"},
		[]string{"level", "levels", "physics", "sprite", "animation", "sound", "audio", "scene", "mesh", "texture"},
		[]string{"Framedrop", "Savepoint", "Quicksave", "Drawcall", "Tilemap", "Noclip", "Deltatime", "Voxelby", "Sidescroll", "Respawn", "Vsync", "Skybox", "Shaderly", "Raycast"},
		[]string{"Keeper of the Frame Budget", "Warden of the Draw Calls", "Inspector of Collision Boxes", "Curator of the Second Level", "Steward of Delta Time", "Closer of Gaps in the Level Geometry", "Holder of the Save Point", "Consultant, Barrels and Crates"}},
	{"backend",
		[]string{"backend", "api", "apis", "endpoint", "graphql", "grpc", "rest", "microservice", "webhook", "router"},
		[]string{"service", "services", "handler", "queue", "worker", "http", "go", "rust", "java", "python", "billing", "payments", "integration"},
		[]string{"Endpoint", "Onceonly", "Restwell", "Throttle", "Payloader", "Statuscode", "Webhook", "Timeout", "Teapot", "Handler", "Middleware", "Retrywell", "Backoff", "Queuewell", "Mutexby", "Queuewell"},
		[]string{"Keeper of the Status Codes", "Warden of the Retry Loop", "Steward of the Message Queue", "Clerk of Accepted Payloads", "Registrar of Endpoints", "Professor of Exponential Backoff", "Custodian of the Undelivered Letters", "Officer for Safe Retries", "Holder of the Mutex", "Returner of Two Hundred OK"}},
	{general, nil, nil,
		[]string{"Semicolon", "Foobar", "Bitwise", "Tabspace", "Ifelse", "Loopwell", "Kernelby", "Stdin", "Devnull", "Symlink", "Shellworth", "Argvale", "Helloworld", "Bashford", "Whileloop", "Newline", "Grepwell", "Pipewell", "Ampersand", "Backslash", "Commitwell", "Branchley", "Stashwell", "Wildcard"},
		[]string{"Generalist, With Honours", "Keeper of Loose Ends", "Officer Without Portfolio", "Reader of the Error Message", "Clerk of Miscellaneous Affairs", "Holder of the Spare Keys", "Steward of the Working Tree", "Consultant, Whatever Comes Next", "Custodian of the Shell History", "Fellow of the Blinking Cursor", "Attendant, Uncommitted Changes", "Registrar of Good Intentions", "Second Opinion on Request", "Bearer of the Clipboard"}},
}

const general = "general"

// ownSurnames and ownTitle are for the manager.
var ownSurnames = []string{"Uptime", "Mainline", "Quorum", "Failover", "Overview", "Runbook", "Goodcall", "Clipboard", "Allclear", "Keepalive"}
