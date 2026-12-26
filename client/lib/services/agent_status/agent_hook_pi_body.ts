// TeamPilot agent-status forwarder for raw pi (managed — do not edit).
// Reference copy of `agentHookPiScriptBody` in agent_hook_installer.dart —
// pi 1.8.0 (badlogic/pi-mono) auto-discovers this module from
// ~/.pi/agent/extensions/ (or <PI_CODING_AGENT_DIR>/extensions/) and binds the
// default export's pi.on handlers (jiti — no build step). Seat identity comes
// from the PTY env stamped at connect; absent env => registers nothing, so a
// plain `pi` run outside TeamPilot is untouched.
const url = process.env.TEAMPILOT_AGENT_STATUS_URL;
const seatSession = process.env.TEAMPILOT_SESSION;
const seatMember = process.env.TEAMPILOT_MEMBER;

export default function (pi) {
	if (!url || !seatSession || !seatMember) return;

	// WSL2 NAT cannot reach the Windows loopback gateway. Windows curl.exe,
	// invoked through WSL interop, performs the request on the host network
	// stack — same trick as the sh forwarder in claude-hook.sh.
	let curl = null;
	try {
		const exe = "/mnt/c/Windows/System32/curl.exe";
		if (process.platform === "linux" && require("node:fs").existsSync(exe)) curl = exe;
	} catch {}

	// Fire-and-forget: pi awaits handler returns, so post is sync and never
	// blocks the agent on status delivery. On WSL the curl.exe launch crosses
	// Win32 interop — bounded for HTTP by --max-time, but the launch itself can
	// stall for seconds under load, so it is detached + unref'd (orphans curl,
	// the request still lands after the CLI exits) and never awaited. Same
	// bridge as the Orca forwarder.
	const spawn = require("node:child_process").spawn;
	const post = (body) => {
		const payload = JSON.stringify(body);
		try {
			if (curl) {
				const child = spawn(curl, [
					"-sS", "--connect-timeout", "1", "--max-time", "3",
					"-H", `X-Session: ${seatSession}`,
					"-H", `X-Member: ${seatMember}`,
					"-H", "Content-Type: application/json",
					"--data-binary", payload, url,
				], { detached: true, stdio: "ignore" });
				child.on("error", () => {});
				child.unref();
			} else {
				fetch(url, {
					method: "POST",
					headers: {
						"X-Session": seatSession,
						"X-Member": seatMember,
						"Content-Type": "application/json",
					},
					body: payload,
					signal: AbortSignal.timeout(3000),
				}).catch(() => {});
			}
		} catch {}
	};
	// pi event -> Claude-Code-shaped payload the TeamPilot normalizer reads.
	// Raw pi has no omp-style session_stop and no approval event; agent_settled
	// is the sole terminal edge — retries, compaction, and queued continuations
	// are all exhausted by the time it fires.
	//
	// Turn result: tracked per run from turn_end so an automatic retry that
	// succeeds clears the transient failure (401/429 then ok), a cancel during a
	// retry wait stays a cancel, and a settle with no stop signal at all counts
	// as a failed run (no reply). Only the fixed result word is posted — error
	// text never leaves pi.
	let turnOutcome = null;
	let sawTurn = false;
	const fromOutcome = (value) =>
		value === "aborted" || value === "cancelled" ? "cancelled" :
		value === "error" || value === "failed" ? "failed" :
		value === "completed" ? "completed" : null;
	const fromStopReason = (reason) =>
		reason === "aborted" ? "cancelled" :
		reason === "error" ? "failed" :
		typeof reason === "string" && reason ? "completed" : null;

	pi.on("agent_start", () => {
		turnOutcome = null;
		sawTurn = false;
		post({ hook_event_name: "UserPromptSubmit" });
	});
	pi.on("tool_call", (event) => post({
		hook_event_name: "PreToolUse",
		tool_name: event?.toolName,
		tool_input: event?.input,
		tool_use_id: event?.toolCallId,
	}));
	pi.on("tool_result", (event) => post({
		hook_event_name: "PostToolUse",
		tool_name: event?.toolName,
		tool_input: event?.input,
		tool_use_id: event?.toolCallId,
	}));
	pi.on("turn_end", (event) => {
		sawTurn = true;
		const next = fromOutcome(event?.outcome) ?? fromStopReason(event?.message?.stopReason);
		if (next) turnOutcome = next;
	});
	// Escape-style cancels report `aborted`; the normalizer reads the Claude
	// Stop `is_interrupt` flag and the explicit turn_outcome to tell a cancel
	// from a failure or a finished turn.
	pi.on("agent_settled", (event) => {
		const aborted = event?.aborted === true;
		let outcome = null;
		if (aborted || turnOutcome === "cancelled") outcome = "cancelled";
		else if (!sawTurn) outcome = null;
		else outcome = turnOutcome === "completed" ? "completed" : "failed";
		if (!outcome) {
			post({ hook_event_name: "Stop", is_interrupt: aborted });
			return;
		}
		post({
			hook_event_name: "Stop",
			is_interrupt: outcome === "cancelled",
			turn_outcome: outcome,
		});
	});
}
