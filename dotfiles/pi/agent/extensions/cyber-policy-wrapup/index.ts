import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const CYBER_POLICY_PATTERN = /\bcyber_policy\b|flagged for possible cybersecurity risk/i;
const DEFAULT_MESSAGES_TO_KEEP = 1;
const DEFAULT_COOLDOWN_MS = 60_000;
const WRAPUP_COMMAND = "ctx-wrapup";

function parsePositiveInt(raw: string | undefined, fallback: number): number {
	if (!raw || !/^\d+$/.test(raw.trim())) return fallback;
	const value = Number.parseInt(raw.trim(), 10);
	return Number.isSafeInteger(value) && value > 0 ? value : fallback;
}

function parseNonNegativeInt(raw: string | undefined, fallback: number): number {
	if (!raw || !/^\d+$/.test(raw.trim())) return fallback;
	const value = Number.parseInt(raw.trim(), 10);
	return Number.isSafeInteger(value) && value >= 0 ? value : fallback;
}

function sessionKey(ctx: ExtensionContext): string {
	const id = ctx.sessionManager?.getSessionId?.();
	return typeof id === "string" && id.length > 0 ? id : "__default__";
}

function findCyberPolicyError(messages: readonly unknown[]): { key: string; errorMessage: string } | undefined {
	for (let i = messages.length - 1; i >= 0; i--) {
		const candidate = messages[i];
		if (!candidate || typeof candidate !== "object") continue;
		const msg = candidate as {
			role?: unknown;
			stopReason?: unknown;
			errorMessage?: unknown;
			timestamp?: unknown;
			responseId?: unknown;
		};
		if (msg.role !== "assistant") continue;
		if (msg.stopReason !== "error" || typeof msg.errorMessage !== "string") return undefined;
		if (!CYBER_POLICY_PATTERN.test(msg.errorMessage)) return undefined;
		const id = typeof msg.responseId === "string" && msg.responseId.length > 0
			? msg.responseId
			: String(msg.timestamp ?? "");
		return { key: `${id}:${msg.errorMessage}`, errorMessage: msg.errorMessage };
	}
	return undefined;
}

export default function (pi: ExtensionAPI) {
	const messagesToKeep = parsePositiveInt(process.env.PI_CYBER_WRAPUP_KEEP, DEFAULT_MESSAGES_TO_KEEP);
	const cooldownMs = parseNonNegativeInt(process.env.PI_CYBER_WRAPUP_COOLDOWN_MS, DEFAULT_COOLDOWN_MS);

	const pending = new Map<string, string>();
	const lastErrorKey = new Map<string, string>();
	const lastTriggeredAt = new Map<string, number>();

	function triggerWrapup(ctx: ExtensionContext, errKey: string): void {
		const sid = sessionKey(ctx);
		if (lastErrorKey.get(sid) === errKey) return;

		const hasWrapup = pi.getCommands().some((cmd) => cmd.name === WRAPUP_COMMAND);
		if (!hasWrapup) {
			lastErrorKey.set(sid, errKey);
			if (ctx.hasUI) {
				ctx.ui.notify(
					"检测到 cyber_policy，但未找到 /ctx-wrapup（请确认 Magic Context 已启用）",
					"warning",
				);
			}
			return;
		}

		const now = Date.now();
		const lastAt = lastTriggeredAt.get(sid) ?? 0;
		if (cooldownMs > 0 && now - lastAt < cooldownMs) {
			lastErrorKey.set(sid, errKey);
			if (ctx.hasUI) {
				const waitSec = Math.ceil((cooldownMs - (now - lastAt)) / 1000);
				ctx.ui.notify(`检测到 cyber_policy，处于 historian compact 冷却期（${waitSec}s 后可再触发）`, "warning");
			}
			return;
		}

		lastErrorKey.set(sid, errKey);
		lastTriggeredAt.set(sid, now);
		const command = `/${WRAPUP_COMMAND} ${messagesToKeep}`;
		if (ctx.hasUI) {
			ctx.ui.notify(`检测到 cyber_policy，正在调用 ${command} 压缩上下文…`, "info");
		}
		// Never resend the refused prompt automatically; only run Magic Context's historian wrapup.
		pi.sendUserMessage(command, { expandPromptTemplates: true });
	}

	pi.on("agent_end", (event, ctx) => {
		const hit = findCyberPolicyError(event.messages);
		if (!hit) return;

		const sid = sessionKey(ctx);
		if (lastErrorKey.get(sid) === hit.key) return;

		if (ctx.hasPendingMessages()) {
			pending.delete(sid);
			triggerWrapup(ctx, hit.key);
			return;
		}
		pending.set(sid, hit.key);
	});

	pi.on("agent_settled", (event, ctx) => {
		const sid = sessionKey(ctx);
		const errKey = pending.get(sid);
		pending.delete(sid);
		if (!errKey || event.aborted) return;
		triggerWrapup(ctx, errKey);
	});
}
