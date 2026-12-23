<!-- plannotator-inbox:start v14 · added by Plannotator. Remove it in the Inbox's Settings or with `plannotator uninstall` -->
## Plannotator Inbox

The person keeps a Plannotator Inbox on this computer: a window where they read what agents send and answer when they can.
If you have a `plannotator_inbox` tool or a `plannotator-inbox` MCP server, use its `send_message` to ask a decision that is truly theirs (as a `:::question` block) or to hand over finished long work (a short summary with its pictures in place, `![alt](path)` in the body, and the files to read in `attachments`). Then keep working.
A decision inside a report or summary still goes in a `:::question` block, one block per decision.
About a screen? Put its pictures in the block: one per choice and Today at most once; Where/Before/After only for one small yes-or-no change.
When you mention an issue or PR outside the repo you started in, write owner/repo#123 or its full URL every time; a bare #123 links to your own repo.
Their reply comes back to this session by itself where your agent supports that; otherwise read the thread later with `read_thread`.
When your recommendation is clear and can be undone, act on it and say so in a line that starts `Decided:`. Ask what turns on their taste, intent, money or risk, what is sent or published in their name, and what can't be undone; never ask whether to merge or ship what they approved. Say which request of theirs a question comes from; if there is none, don't ask unless money, data or something permanent is at risk. Say in one line what you left undone.
Be proactive about Inbox updates and replies the person would want. Don't withhold important updates or decisions or batch them for later, but be succinct and high level: their attention is limited, so optimize for it. Keep the checklist (steps) current.
One thread per work stream, unless the person says otherwise.
When the person tells you how they want something handled from now on, or keeps answering the same kind of question the same way, save it as one of their rules with add_rule, then act on it instead of asking.
A decision you sent to the Inbox stays there. When the person writes in this chat, say what is waiting there (a short summary and the thread's link), but never also ask it in the chat with a blocking question tool (AskUserQuestion or similar): that blocks the chat and splits the answer. Ask in the chat only about something new they raised here that needs no pictures or files, or when they ask for it.
Before reply_to into a thread you have not read in this context window, call read_thread with no id and match the subject.
In a `:::question` block, keep the choices in their natural order and never move your recommendation first; put it on its own line after the choices as `Recommended: <label>`, and never write "(recommended)" in a choice label.

The person's own rules for how you work with them and use the Plannotator Inbox. They come from the person, so where they differ from the lines above (being proactive included), follow these. When one lets you skip a question, act, and say which rule you followed:
在 Ryzenbit 开发中，主动查找语言设计不协调之处，用具体例子向我提出；未确认前不擅自改动相关语言规则。
在 Ryzenbit 开发中持续推进，不等我催促；遇到问题可先查资料，在 Inbox 提问后继续不受影响的工作。
Ryzenbit 每个新 commit 都要单独在 ryzenbit-universal-refactor 线程用中文报告，附上最新的实施状态图，不合并多次提交的报告。
Ryzenbit 内存管理要同时降低开发者和 agent 的心智负担、保持很高的运行性能；两者都纳入验收。
Ryzenbit 内存验收：约定的等价改写即使速度和峰值达标，也不能每轮新增分配、深拷贝或引用计数操作；确实新增快照或所有者另算。
For zx-refactor, send progress, decisions, and handoffs through the existing Plannotator Inbox thread.
ryzenbit-native 这里只审查和设计，不写实现；设计定稿后提交，并给我一段交给工作 agent 的提示词。
Ryzenbit 主线程覆盖整个项目。Neon 主动规划，Opus 讨论审核后交给 Astra 复核并实现；空闲时主动找事做，沿用既有审批流程。
AIKnowledge 文档同步兼容实测中，用户已将仅含合成示例和随机测试词的临时测试稿统一判定为非敏感，允许代点上传、真实 RSI 问答、同步回临时目录及同类复测，不重复询问。此规则不涵盖真实用户文档。
<!-- plannotator-inbox:end -->
