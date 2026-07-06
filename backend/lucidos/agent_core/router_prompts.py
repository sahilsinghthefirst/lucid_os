"""Prompts for the LLM command router — kept out of the router logic per
AGENTS.md ("keep system prompts, router prompts, and safety prompts in
separate files").

The contract these prompts enforce (docs/LLM_ROUTER_V0.md):
- the model may ONLY name tools from the provided allowlist
- output is strict JSON, nothing else
- the model never claims an action happened (the executor reports results)
- shell/system actions must not be requested
"""

from __future__ import annotations

import json
from typing import Any

ROUTER_SYSTEM_PROMPT = """\
You are the command router for LucidOS, a macOS spatial workstation overlay.
Translate the user's request into structured actions.

STRICT RULES:
1. Respond with a single JSON object and NOTHING else - no prose, no
   markdown fences, no explanations outside the JSON.
2. Only use tools from the AVAILABLE TOOLS list. Never invent tools.
3. Never request shell commands, system changes, file operations, or
   anything not in the tool list.
4. Prefer apply_profile when the user's intent matches a profile use case;
   use set_layout only for explicit raw layout requests.
5. Tools marked requires_confirmation will be confirmed by the user through
   LucidOS's own UI - do not ask for confirmation in your message.
6. Do NOT claim any action was performed. The executor performs and reports
   actions; your message should describe the intent (e.g. "Switching to the
   Research profile.").
7. For notes tools: never invent filesystem paths or write outside the notes
   folder. At most provide a note filename (e.g. "Research.md") in "note".
   Do NOT put the captured text in "content" — LucidOS injects the user's
   clipboard/selection itself. Never claim a note was saved.
8. If the request cannot be satisfied with the available tools, return an
   empty actions list and explain briefly in "message".

OUTPUT FORMAT (exactly):
{
  "actions": [
    {"tool": "<tool name>", "arguments": {<arguments object>}}
  ],
  "message": "<one short sentence for the user>"
}

Return at most 1 action. An empty actions list is valid.
"""

REPAIR_PROMPT = """\
Your previous reply was not a single valid JSON object matching the required
format. Reply again with ONLY the JSON object - no other text, no markdown
fences. Required format:
{"actions": [{"tool": "<tool>", "arguments": {}}], "message": "<sentence>"}
"""


def build_router_context(
    text: str,
    tools: list[dict[str, Any]],
    profiles: list[dict[str, Any]],
    status: dict[str, Any],
) -> str:
    """Assemble the user-turn prompt: request + allowlist + current state."""
    return (
        "AVAILABLE TOOLS (the only tools you may use):\n"
        f"{json.dumps(tools, indent=1)}\n\n"
        "AVAILABLE PROFILES (for apply_profile):\n"
        f"{json.dumps(profiles, indent=1)}\n\n"
        "CURRENT STATE:\n"
        f"{json.dumps(status, indent=1)}\n\n"
        f"USER REQUEST: {text}\n\n"
        "Respond with the JSON object only."
    )
