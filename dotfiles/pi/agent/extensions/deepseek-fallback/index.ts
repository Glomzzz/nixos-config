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

export default function (pi: ExtensionAPI) {
	let registry: ExtensionContext["modelRegistry"];
	pi.on("session_start", (_, ctx) => {
		registry = ctx.modelRegistry;
	});

	pi.registerProvider("sub2api-opencode-go", {
		api: "openai-responses",
		streamSimple(model, context, options) {
			const primary = streamSimple(model, context, options);
			const backup = model.id === flash && registry?.find("sub2api-minimax", flash);
			if (!backup || !registry.hasConfiguredAuth(backup)) return primary;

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
						for await (const next of registry.streamSimple(backup, context, rest)) output.push(next);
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
