from __future__ import annotations

from html.parser import HTMLParser
from urllib.parse import urlencode

import httpx
from fastapi import HTTPException


class _DuckDuckGoParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.results: list[dict[str, str]] = []
        self._active: dict[str, str] | None = None
        self._capture: str | None = None

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        attributes = dict(attrs)
        classes = attributes.get("class", "") or ""
        if tag == "a" and "result__a" in classes.split():
            self._active = {"title": "", "url": attributes.get("href") or ""}
            self._capture = "title"
        elif tag in {"a", "div"} and "result__snippet" in classes.split():
            self._capture = "snippet"

    def handle_data(self, data: str) -> None:
        if self._active is not None and self._capture:
            self._active[self._capture] = (
                self._active.get(self._capture, "") + data
            ).strip()

    def handle_endtag(self, tag: str) -> None:
        if tag == "a" and self._active is not None:
            if self._active.get("title"):
                self.results.append(self._active)
            self._active = None
            self._capture = None
        elif tag == "div" and self._capture == "snippet":
            self._capture = None


async def search_duckduckgo(query: str) -> str:
    url = f"https://html.duckduckgo.com/html/?{urlencode({'q': query[:500]})}"
    try:
        async with httpx.AsyncClient(
            timeout=15, follow_redirects=True, headers={"User-Agent": "LocalBackend/1.0"}
        ) as client:
            response = await client.get(url)
            response.raise_for_status()
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="DuckDuckGo search timed out") from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="DuckDuckGo search failed") from exc
    parser = _DuckDuckGoParser()
    parser.feed(response.text)
    return "\n".join(
        f"- {item['title']} ({item['url']}) {item.get('snippet', '')}"
        for item in parser.results[:5]
    ) or "No search results were found."
