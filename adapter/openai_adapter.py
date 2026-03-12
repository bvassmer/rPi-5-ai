#!/usr/bin/env python3

from __future__ import annotations

import json
import logging
import os
import time
import uuid
from typing import Any, AsyncGenerator

import httpx
from fastapi import FastAPI, HTTPException
from fastapi.responses import JSONResponse, StreamingResponse


BACKEND_BASE_URL = os.getenv("BACKEND_BASE_URL", "http://127.0.0.1:8000").rstrip("/")
REQUEST_TIMEOUT_SECONDS = float(os.getenv("OPENAI_ADAPTER_TIMEOUT_SECONDS", "120"))

app = FastAPI(title="Hailo OpenAI Adapter", version="0.1.0")
logger = logging.getLogger("hailo-openai-adapter")


def _normalize_role(role: Any) -> str:
    normalized = str(role or "user").strip().lower()
    if normalized == "developer":
        return "system"
    if normalized in {"system", "user", "assistant", "tool"}:
        return normalized
    return "user"


def _content_part_to_text(part: Any) -> str:
    if isinstance(part, str):
        return part.strip()

    if isinstance(part, dict):
        part_type = str(part.get("type", "")).strip().lower()

        if part_type in {"text", "input_text", "output_text"}:
            return str(part.get("text") or part.get("content") or "").strip()

        if part_type in {"image_url", "input_image", "image"}:
            image_url = part.get("image_url") or part.get("url") or part.get("image")
            if isinstance(image_url, dict):
                url = str(image_url.get("url") or "").strip()
            else:
                url = str(image_url or "").strip()
            return f"[image: {url}]" if url else "[image]"

        if "text" in part or "content" in part:
            return str(part.get("text") or part.get("content") or "").strip()

    return str(part or "").strip()


def _normalize_content(content: Any) -> str:
    if isinstance(content, list):
        parts = [_content_part_to_text(part) for part in content]
        return "\n".join(part for part in parts if part)
    return _content_part_to_text(content)


def _normalize_messages(messages: list[dict[str, Any]]) -> list[dict[str, str]]:
    normalized_messages: list[dict[str, str]] = []
    for msg in messages:
        content = _normalize_content(msg.get("content", ""))
        normalized_messages.append(
            {
                "role": _normalize_role(msg.get("role", "user")),
                "content": content,
            }
        )
    return normalized_messages


def _now_ts() -> int:
    return int(time.time())


def _openai_chat_response(model: str, content: str, finish_reason: str = "stop") -> dict[str, Any]:
    return {
        "id": f"chatcmpl-{uuid.uuid4().hex[:24]}",
        "object": "chat.completion",
        "created": _now_ts(),
        "model": model,
        "choices": [
            {
                "index": 0,
                "message": {"role": "assistant", "content": content},
                "finish_reason": finish_reason,
            }
        ],
    }


def _openai_chunk(
    model: str,
    content: str,
    finish_reason: str | None = None,
    *,
    chunk_id: str | None = None,
    role: str | None = None,
    created: int | None = None,
) -> dict[str, Any]:
    delta: dict[str, Any] = {}
    if role:
        delta["role"] = role
    if content or not role:
        delta["content"] = content
    return {
        "id": chunk_id or f"chatcmpl-{uuid.uuid4().hex[:24]}",
        "object": "chat.completion.chunk",
        "created": created or _now_ts(),
        "model": model,
        "choices": [{"index": 0, "delta": delta, "finish_reason": finish_reason}],
    }


def _messages_to_prompt(messages: list[dict[str, Any]]) -> str:
    lines: list[str] = []
    for msg in _normalize_messages(messages):
        role = msg["role"]
        content = msg["content"]
        if content:
            lines.append(f"{role.upper()}: {content}")
    lines.append("ASSISTANT:")
    return "\n\n".join(lines)


def _extract_text(payload: dict[str, Any]) -> str:
    if isinstance(payload.get("message"), dict):
        return str(payload["message"].get("content", ""))
    return str(payload.get("response", ""))


def _extract_backend_error(payload: dict[str, Any]) -> str | None:
    error = payload.get("error")
    if isinstance(error, dict):
        message = error.get("message") or error.get("detail") or error.get("error")
        if message:
            return str(message).strip()
    elif error:
        return str(error).strip()

    for key in ("detail", "message"):
        value = payload.get(key)
        if value:
            return str(value).strip()

    return None


def _format_backend_error(path: str, detail: str) -> str:
    cleaned = " ".join(str(detail).split())
    if len(cleaned) > 400:
        cleaned = f"{cleaned[:397]}..."
    return f"{path}: {cleaned}" if cleaned else f"{path}: backend request failed"


async def _iter_backend_json_stream(response: httpx.Response) -> AsyncGenerator[dict[str, Any], None]:
    decoder = json.JSONDecoder()
    buffer = ""

    async for chunk in response.aiter_text():
        if not chunk:
            continue
        buffer += chunk

        while buffer:
            stripped = buffer.lstrip()
            if stripped is not buffer:
                buffer = stripped
            if not buffer:
                break

            try:
                item, index = decoder.raw_decode(buffer)
            except json.JSONDecodeError:
                break

            buffer = buffer[index:]
            if isinstance(item, dict):
                yield item


async def _get_installed_models(client: httpx.AsyncClient) -> list[str]:
    try:
        response = await client.get(f"{BACKEND_BASE_URL}/api/tags")
        response.raise_for_status()
        data = response.json()
    except Exception as exc:  # pragma: no cover
        raise HTTPException(status_code=503, detail=f"Unable to query backend model tags: {exc}")
    return [m.get("name", "") for m in data.get("models", []) if m.get("name")]


async def _call_backend_chat(
    client: httpx.AsyncClient,
    model: str,
    messages: list[dict[str, Any]],
    temperature: float,
    top_p: float,
    stream: bool,
) -> httpx.Response:
    normalized_messages = _normalize_messages(messages)
    payload = {
        "model": model,
        "messages": normalized_messages,
        "stream": stream,
        "options": {"temperature": temperature, "top_p": top_p},
    }
    return await client.post(f"{BACKEND_BASE_URL}/api/chat", json=payload)


async def _call_backend_generate(
    client: httpx.AsyncClient,
    model: str,
    messages: list[dict[str, Any]],
    temperature: float,
    top_p: float,
    stream: bool,
) -> httpx.Response:
    payload = {
        "model": model,
        "prompt": _messages_to_prompt(messages),
        "stream": stream,
        "options": {"temperature": temperature, "top_p": top_p},
    }
    return await client.post(f"{BACKEND_BASE_URL}/api/generate", json=payload)


@app.get("/health")
async def health() -> JSONResponse:
    return JSONResponse({"status": "ok", "backend": BACKEND_BASE_URL})


@app.get("/v1/models")
@app.get("/models")
async def list_models() -> JSONResponse:
    timeout = httpx.Timeout(REQUEST_TIMEOUT_SECONDS)
    async with httpx.AsyncClient(timeout=timeout) as client:
        models = await _get_installed_models(client)
    return JSONResponse(
        {
            "object": "list",
            "data": [
                {"id": model, "object": "model", "owned_by": "hailo-local", "created": _now_ts()}
                for model in models
            ],
        }
    )


@app.post("/v1/chat/completions", response_model=None)
async def chat_completions(body: dict[str, Any]) -> Any:
    model = str(body.get("model", "")).strip()
    messages = body.get("messages", [])
    stream = bool(body.get("stream", False))
    temperature = float(body.get("temperature", 0.2))
    top_p = float(body.get("top_p", 0.9))

    if not model:
        raise HTTPException(status_code=400, detail="model is required")
    if not isinstance(messages, list) or not messages:
        raise HTTPException(status_code=400, detail="messages must be a non-empty list")

    normalized_messages = _normalize_messages(messages)
    timeout = httpx.Timeout(REQUEST_TIMEOUT_SECONDS)

    async def event_stream() -> AsyncGenerator[str, None]:
        async with httpx.AsyncClient(timeout=timeout) as client:
            stream_id = f"chatcmpl-{uuid.uuid4().hex[:24]}"
            created = _now_ts()
            last_backend_error: str | None = None

            try:
                installed = await _get_installed_models(client)
            except HTTPException as exc:
                err = {
                    "error": {
                        "message": str(exc.detail),
                        "type": "backend_error",
                        "code": "backend_unavailable",
                    }
                }
                yield f"data: {json.dumps(err)}\n\n"
                yield "data: [DONE]\n\n"
                return

            if model not in installed:
                err = {
                    "error": {
                        "message": f"model '{model}' not found",
                        "type": "invalid_request_error",
                        "code": "model_not_found",
                    }
                }
                yield f"data: {json.dumps(err)}\n\n"
                yield "data: [DONE]\n\n"
                return

            yield f"data: {json.dumps(_openai_chunk(model, '', chunk_id=stream_id, role='assistant', created=created))}\n\n"

            for path, payload in (
                (
                    "/api/chat",
                    {
                        "model": model,
                        "messages": normalized_messages,
                        "stream": True,
                        "options": {"temperature": temperature, "top_p": top_p},
                    },
                ),
                (
                    "/api/generate",
                    {
                        "model": model,
                        "prompt": _messages_to_prompt(messages),
                        "stream": True,
                        "options": {"temperature": temperature, "top_p": top_p},
                    },
                ),
            ):
                yielded_any = False
                try:
                    async with client.stream("POST", f"{BACKEND_BASE_URL}{path}", json=payload) as res:
                        if res.status_code >= 400:
                            body = (await res.aread()).decode("utf-8", errors="replace").strip()
                            last_backend_error = _format_backend_error(
                                path,
                                body or f"HTTP {res.status_code}",
                            )
                            logger.warning("Backend stream request failed: %s", last_backend_error)
                            continue

                        async for item in _iter_backend_json_stream(res):
                            backend_error = _extract_backend_error(item)
                            if backend_error:
                                last_backend_error = _format_backend_error(path, backend_error)
                                logger.warning("Backend stream payload error: %s", last_backend_error)
                                break

                            chunk_text = _extract_text(item)
                            if chunk_text:
                                yielded_any = True
                                yield f"data: {json.dumps(_openai_chunk(model, chunk_text, chunk_id=stream_id, created=created))}\n\n"

                            if item.get("done"):
                                yield f"data: {json.dumps(_openai_chunk(model, '', 'stop', chunk_id=stream_id, created=created))}\n\n"
                                yield "data: [DONE]\n\n"
                                return

                    if yielded_any:
                        yield f"data: {json.dumps(_openai_chunk(model, '', 'stop', chunk_id=stream_id, created=created))}\n\n"
                        yield "data: [DONE]\n\n"
                        return

                    if not last_backend_error:
                        last_backend_error = _format_backend_error(path, "stream ended without yielding any tokens")
                except Exception as exc:
                    if yielded_any:
                        yield f"data: {json.dumps(_openai_chunk(model, '', 'stop', chunk_id=stream_id, created=created))}\n\n"
                        yield "data: [DONE]\n\n"
                        return

                    last_backend_error = _format_backend_error(path, repr(exc))
                    logger.warning("Backend stream exception: %s", last_backend_error)
                    continue

            for path, call_backend in (
                ("/api/chat", _call_backend_chat),
                ("/api/generate", _call_backend_generate),
            ):
                try:
                    response = await call_backend(client, model, messages, temperature, top_p, False)
                    if response.status_code >= 400:
                        detail = response.text.strip() or f"HTTP {response.status_code}"
                        last_backend_error = _format_backend_error(path, detail)
                        logger.warning("Backend non-stream fallback failed: %s", last_backend_error)
                        continue

                    payload = response.json()
                    backend_error = _extract_backend_error(payload)
                    if backend_error:
                        last_backend_error = _format_backend_error(path, backend_error)
                        logger.warning("Backend non-stream payload error: %s", last_backend_error)
                        continue

                    chunk_text = _extract_text(payload)
                    yield f"data: {json.dumps(_openai_chunk(model, chunk_text, chunk_id=stream_id, created=created))}\n\n"
                    yield f"data: {json.dumps(_openai_chunk(model, '', 'stop', chunk_id=stream_id, created=created))}\n\n"
                    yield "data: [DONE]\n\n"
                    return
                except Exception as exc:
                    last_backend_error = _format_backend_error(path, repr(exc))
                    logger.warning("Backend non-stream exception: %s", last_backend_error)
                    continue

        err = {
            "error": {
                "message": last_backend_error or "No working backend streaming endpoint available",
                "type": "backend_error",
                "code": "backend_unavailable",
            }
        }
        yield f"data: {json.dumps(err)}\n\n"
        yield "data: [DONE]\n\n"

    async with httpx.AsyncClient(timeout=timeout) as client:
        installed = await _get_installed_models(client)
        if model not in installed:
            raise HTTPException(status_code=404, detail=f"model '{model}' not found")

        if stream:
            return StreamingResponse(event_stream(), media_type="text/event-stream")

        # Non-streaming path
        response = await _call_backend_chat(client, model, messages, temperature, top_p, False)
        if response.status_code >= 400:
            response = await _call_backend_generate(client, model, messages, temperature, top_p, False)
            if response.status_code >= 400:
                detail = response.text
                raise HTTPException(status_code=502, detail=f"backend request failed: {detail}")

        payload = response.json()
        text = _extract_text(payload)
        openai_payload = _openai_chat_response(model, text)

        # Populate usage when backend returns token counters.
        prompt_tokens = int(payload.get("prompt_eval_count") or 0)
        completion_tokens = int(payload.get("eval_count") or 0)
        if prompt_tokens or completion_tokens:
            openai_payload["usage"] = {
                "prompt_tokens": prompt_tokens,
                "completion_tokens": completion_tokens,
                "total_tokens": prompt_tokens + completion_tokens,
            }

        return JSONResponse(openai_payload)
