import {
	createAssistantMessageEventStream,
	isContextOverflow,
	isRetryableAssistantError,
	streamSimple,
	type AssistantMessageEvent,
} from "@earendil-works/pi-ai/compat";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const flash = "deepseek-v4.1-flash";
// Pi deliberately won't retry an exhausted account. The other group has its own quota.
const exhausted = /GoUsageLimitError|usage limit reached|insufficient[_ ](?:quota|balance)|quota exceeded|out of budget|available balance|\b402\b/i;

function singleText(content: unknown): string | undefined {
	if (typeof content === "string") return content;
	if (Array.isArray(content) && content.length === 1 && typeof content[0]?.text === "string") return content[0].text;
}

function responsesInput(payload: unknown) {
	return payload && typeof payload === "object" && "input" in payload && Array.isArray(payload.input)
		? payload.input : [];
}

// PCC changes the role and content of a carrier in place in the input order.
function developerNotices(before: ReturnType<typeof responsesInput>, after: ReturnType<typeof responsesInput>) {
	const notices = new Map<string, string>();
	if (before.length !== after.length) return notices;
	for (const [i, item] of before.entries()) {
		if (item?.role !== "user" || after[i]?.role !== "developer") continue;
		const marker = singleText(item.content);
		const text = singleText(after[i].content);
		if (marker?.startsWith("<pi-codex-developer-carrier:") && text) notices.set(marker, text);
	}
	return notices;
}

export default function (pi: ExtensionAPI) {
	let registry: ExtensionContext["modelRegistry"];
	pi.on("session_start", (_, ctx) => {
		registry = ctx.modelRegistry;
	});

	pi.registerProvider("sub2api-opencode-go", {
		api: "openai-responses",
		streamSimple(model, context, options) {
			const backup = model.id === flash && registry?.find("sub2api-minimax", flash);
			if (!backup || !registry.hasConfiguredAuth(backup)) return streamSimple(model, context, options);

			// PCC replaces opaque user placeholders with developer notices in Responses input.
			// Keep that mapping for this request only: Messages cannot resolve those placeholders.
			let notices = new Map<string, string>();
			const primary = streamSimple(model, context, {
				...options,
				async onPayload(payload, target) {
					const before = responsesInput(payload);
					const rewritten = await options?.onPayload?.(payload, target);
					notices = developerNotices(before, responsesInput(rewritten ?? payload));
					return rewritten;
				},
			});

			const output = createAssistantMessageEventStream();
			const forward = async () => {
				// A Responses stream can fail just after start. Never replay text or tool calls.
				let start: Extract<AssistantMessageEvent, { type: "start" }> | undefined;
				let emitted = false;
				for await (const event of primary) {
					if (event.type === "start") {
						start = event;
						continue;
					}
					if (
						!emitted &&
						event.type === "error" &&
						event.reason === "error" &&
						!options?.signal?.aborted &&
						!isContextOverflow(event.error, model.contextWindow) &&
						(isRetryableAssistantError(event.error) || exhausted.test(event.error.errorMessage ?? ""))
					) {
						// Let Pi resolve MiniMax's own credentials and Messages endpoint.
						const { apiKey, headers, env, ...rest } = options ?? {};
						const messages = context.messages.map(message => {
							if (message.role !== "user") return message;
							const marker = singleText(message.content);
							const text = marker && notices.get(marker);
							return text ? { ...message, content: text } : message;
						});
						for await (const next of registry.streamSimple(backup, { ...context, messages }, rest)) output.push(next);
						return;
					}
					if (!emitted && start) output.push(start);
					emitted = true;
					output.push(event);
				}
			};
			void forward().catch(async () => {
				// If the secondary cannot be initialized, preserve the primary failure.
				output.push({ type: "error", reason: "error", error: await primary.result() });
			}).finally(() => output.end());
			return output;
		},
	});
}
