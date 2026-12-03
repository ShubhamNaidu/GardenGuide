"""The agent loop, written by hand so every step is visible.

1. Send the conversation and the list of tools to the AI.
2. If it asks for tools: run them, add the results to the conversation, go to 1.
3. If it just answers: done.
"""

from collections.abc import Iterator
from typing import Any

from google import genai
from google.genai import errors, types

from app.ai.agent.tools import TOOLS, ToolContext, run_tool
from app.ai.gemini import NETWORK_ERRORS, should_try_backup
from app.config import get_settings

MAX_STEPS = 6  # stops a confused AI from looping forever


def _tool_list() -> types.Tool:
    return types.Tool(
        function_declarations=[
            types.FunctionDeclaration(
                name=name, description=tool.description, parameters_json_schema=tool.args.model_json_schema()
            )
            for name, tool in TOOLS.items()
        ]
    )


def run_agent(
    client: genai.Client, system: str, contents: list[types.Content], ctx: ToolContext
) -> Iterator[dict[str, Any]]:
    """Yields small events (text, tool, action) as things happen, so the app can show them live."""
    settings = get_settings()
    model = settings.gemini_model
    config = types.GenerateContentConfig(
        system_instruction=system,
        tools=[_tool_list()],
        automatic_function_calling=types.AutomaticFunctionCallingConfig(disable=True),  # we run the loop ourselves
        max_output_tokens=4000,
        thinking_config=types.ThinkingConfig(thinking_level="LOW"),
        http_options=types.HttpOptions(timeout=25_000),  # chat shouldn't wait a minute before trying the backup
    )

    for _ in range(MAX_STEPS):
        parts: list[types.Part] = []
        reason = None
        while True:
            try:
                for chunk in client.models.generate_content_stream(model=model, contents=contents, config=config):
                    if not chunk.candidates:
                        continue
                    candidate = chunk.candidates[0]
                    reason = candidate.finish_reason or reason
                    for part in (candidate.content and candidate.content.parts) or []:
                        parts.append(part)  # kept exactly as sent: the AI needs its own notes back
                        if part.text and not part.thought:
                            yield {"type": "text", "text": part.text}
                break
            except (errors.APIError, *NETWORK_ERRORS) as error:
                # Overloaded or silent before it said anything: try the smaller model.
                if should_try_backup(error) and not parts and model != settings.gemini_backup_model:
                    config.http_options = None  # the last chance gets the normal, longer limit
                    model = settings.gemini_backup_model
                    continue
                raise

        calls = [p.function_call for p in parts if p.function_call]
        if not calls:
            if reason == types.FinishReason.MAX_TOKENS:
                yield {"type": "text", "text": " … (answer cut off)"}
            elif not any(p.text and not p.thought for p in parts):
                yield {"type": "error", "message": "Garden Buddy couldn't answer that. Try asking another way."}
            return

        contents.append(types.Content(role="model", parts=parts))
        results = []
        for call in calls:
            tool = TOOLS.get(call.name or "")
            yield {"type": "tool", "label": tool.chip if tool else "Thinking"}
            before = len(ctx.actions)
            result = run_tool(ctx, call.name or "", call.args or {})
            for action in ctx.actions[before:]:
                yield {"type": "action", "id": action.id, "label": action.label, "plant_id": action.plant_id, "status": "pending"}
            results.append(
                types.Part(function_response=types.FunctionResponse(id=call.id, name=call.name, response=result))
            )
        # All results go back together in one message.
        contents.append(types.Content(role="user", parts=results))

    yield {"type": "error", "message": "That took too many steps. Try a simpler question."}
