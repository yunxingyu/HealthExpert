"""What the model writes, read by the A2UI SDK, and what the renderer receives.

A conversation keeps one `Canvas`, which holds two `RendererState`s:

    drafted   the surfaces as the model wrote them, macros included, over the
              catalogs the model was offered. The SDK processor checks every
              block against it, so `surface("home", update=true)` in turn
              nine is checked against what turn two drew there.
    wire      the same surfaces as the renderer holds them: macros expanded,
              over the whole health catalog. Every message is applied here
              before it is sent, so nothing leaves the server that a renderer
              would reject.

A turn reads the model through a `Drawing`, which turns the processor's stream
parts into events for the transport:

    ("text", prose)                   prose for the transcript
    ("ui", surface_id, messages)      A2UI for the renderer, already validated
    ("rejected", reason, source)      a block that was refused, for the model

The host never rewrites what the model wrote. Its part is data: when a surface
binds a root the host owns (`brain/data.py`), the host sends that root's value
as an ordinary `updateDataModel`, and sends it again whenever it changes.
"""

from __future__ import annotations

import json
import re
from collections.abc import Callable, Iterable
from dataclasses import dataclass, field
from typing import Any

from a2ui.parser import A2uiPart, ErrorPart, TextPart, to_message_dicts
from a2ui.processor import A2uiRequestProcessor

from .catalog import PROTOCOL_VERSION, negotiate, processor_for, renderer_state
from .data import components_of, roots_bound
from .macros import EXPANDER, MACRO_NAMES

#: Surfaces that last the whole conversation.
STANDING_SURFACES = ("home",)

#: The values a surface may bind, by root, for one surface id.
Values = Callable[[str], dict[str, Any]]


def delete_surface(surface_id: str) -> dict[str, Any]:
    return {"version": PROTOCOL_VERSION, "deleteSurface": {"surfaceId": surface_id}}


def update_data(surface_id: str, path: str, value: Any) -> dict[str, Any]:
    return {
        "version": PROTOCOL_VERSION,
        "updateDataModel": {"surfaceId": surface_id, "path": path, "value": value},
    }


def surface_of(message: dict[str, Any]) -> str | None:
    for body in message.values():
        if isinstance(body, dict) and isinstance(body.get("surfaceId"), str):
            return body["surfaceId"]
    return None


def _stamp(value: Any) -> str:
    return json.dumps(value, sort_keys=True, default=str)


@dataclass
class Canvas:
    """The surfaces one conversation's renderer holds, and the data they bind."""

    #: The renderer's `a2uiRendererCapabilities`, which choose the catalog.
    capabilities: Any = None
    drafted: Any = None
    wire: Any = field(default_factory=renderer_state)
    #: The host roots each surface binds.
    binds: dict[str, set[str]] = field(default_factory=dict)
    _processors: dict[str, A2uiRequestProcessor] = field(default_factory=dict)

    # -- the processor --------------------------------------------------------

    def negotiate(self, capabilities: Any) -> str | None:
        """Adopts the renderer's capabilities, if they changed.

        Returns why not when the renderer supports none of this agent's
        catalogs (the SDK's `resolve_catalogs` refuses them), and keeps the
        capabilities it had: drawing in a catalog the renderer cannot show is
        the one thing a turn must not do.
        """
        if capabilities is None or _stamp(capabilities) == _stamp(self.capabilities):
            return None
        try:
            negotiate(capabilities)
        except Exception as error:  # noqa: BLE001 - the SDK's A2uiCatalogError, reported
            return f"The renderer supports none of this agent's catalogs: {error}"
        self.capabilities = capabilities
        self._processors.clear()
        return None

    def processor(self, surface_id: str) -> A2uiRequestProcessor:
        """The processor for a turn that draws into `surface_id` by default."""
        found = self._processors.get(surface_id)
        if found is None:
            found = processor_for(surface_id, self.capabilities)
            if len(self._processors) > 8:
                self._processors.clear()
            self._processors[surface_id] = found
        if self.drafted is None or not found.accepts_state(self.drafted):
            self.drafted = found.create_state()
        return found

    # -- what the renderer holds ---------------------------------------------

    @property
    def surfaces(self) -> set[str]:
        return set(self.wire.surface_ids)

    def drop(self, surface_ids: Iterable[str]) -> None:
        """Forgets surfaces the renderer no longer holds."""
        for surface_id in surface_ids:
            for state in (self.drafted, self.wire):
                if state is not None and state.get_surface(surface_id) is not None:
                    state.apply(delete_surface(surface_id))
            self.binds.pop(surface_id, None)

    def reconcile(self, held: Iterable[str] | None) -> list[dict[str, Any]]:
        """Agrees with the renderer about which surfaces exist.

        `held` is what the renderer says it holds. Surfaces this server drew
        and the renderer no longer holds are forgotten. A standing surface the
        renderer holds and this server never drew (the server restarted) is
        deleted, so the next panel is created rather than updated blind.
        """
        if held is None:
            return []
        held = {str(surface_id) for surface_id in held}
        self.drop(self.surfaces - held)
        return [
            delete_surface(surface_id)
            for surface_id in sorted(held - self.surfaces)
            if surface_id in STANDING_SURFACES
        ]

    def data_of(self, surface_id: str) -> dict[str, Any]:
        surface = self.wire.get_surface(surface_id)
        if surface is None:
            return {}
        value = surface.data_model.get("/")
        return value if isinstance(value, dict) else {}

    def edits(self, reported: dict[str, Any] | None) -> dict[str, Any]:
        """The record fields the person changed on screen, by surface.

        `reported` is the renderer's data model, by surface. A value counts
        when it differs from what this server last put there, so a surface
        that only shows the record says nothing. The mirror takes the reported
        values, so the same edit is not counted twice.
        """
        changed: dict[str, Any] = {}
        for surface_id, data in (reported or {}).items():
            if not isinstance(data, dict) or not isinstance(data.get("health"), dict):
                continue
            if self.wire.get_surface(surface_id) is None:
                continue
            held = self.data_of(surface_id).get("health")
            held = held if isinstance(held, dict) else {}
            for key, value in data["health"].items():
                if key == "goals" and isinstance(value, dict):
                    for metric, target in value.items():
                        had = held.get("goals", {}).get(metric) if isinstance(held.get("goals"), dict) else None
                        if _stamp(target) != _stamp(had):
                            changed.setdefault("goals", {})[metric] = target
                elif _stamp(value) != _stamp(held.get(key)):
                    changed[key] = value
        return changed

    # -- the data surfaces bind ----------------------------------------------

    def observe(self, messages: Iterable[dict[str, Any]]) -> set[str]:
        """Records the roots these messages bind; returns surfaces that gained one."""
        gained: set[str] = set()
        for message in messages:
            surface_id, components = components_of(message)
            if surface_id and components:
                bound = roots_bound(components)
                if bound - self.binds.get(surface_id, set()):
                    gained.add(surface_id)
                self.binds.setdefault(surface_id, set()).update(bound)
            deleted = message.get("deleteSurface")
            if isinstance(deleted, dict):
                self.binds.pop(deleted.get("surfaceId", ""), None)
        return gained

    def provide(
        self, values: Values, surfaces: Iterable[str] | None = None
    ) -> list[dict[str, Any]]:
        """`updateDataModel` for every bound root whose value is not on screen.

        Compared against the wire mirror, which holds what was sent and what
        the person has since set, so a value goes out only when it differs.
        Applied to the mirror as sent.
        """
        out: list[dict[str, Any]] = []
        for surface_id in list(surfaces) if surfaces is not None else list(self.binds):
            bound = self.binds.get(surface_id)
            if not bound or self.wire.get_surface(surface_id) is None:
                continue
            offered = values(surface_id)
            held = self.data_of(surface_id)
            for root in sorted(bound):
                if root not in offered:
                    continue
                if _stamp(offered[root]) != _stamp(held.get(root)):
                    out.append(update_data(surface_id, f"/{root}", offered[root]))
        for message in out:
            self.wire.apply(message)
        return out


# --------------------------------------------------------------------------
# One round of the model's output
# --------------------------------------------------------------------------


class Drawing:
    """Reads one round of model output through the SDK, into transport events.

    `surface_id` is where a block that names no surface draws. `creatable` is
    the set of new surfaces this round may create: its own, and the standing
    panels. A block may update any surface the renderer already holds.
    """

    def __init__(
        self,
        canvas: Canvas,
        surface_id: str,
        values: Values,
        creatable: Iterable[str] | str | None = None,
    ) -> None:
        self.canvas = canvas
        self.surface_id = surface_id
        self.values = values
        self.creatable = (
            {surface_id, *STANDING_SURFACES}
            if creatable is None
            else set(creatable)
        )
        self.processor = canvas.processor(surface_id)
        self.stream = self.processor.open_stream(
            wrapped=True, state=canvas.drafted, after_rejected_block="continue"
        )
        self.gate = FenceGate()
        self.raw: list[str] = []
        #: The surface whose block was refused, until that block ends.
        self._refused: str | None = None
        self.drawn: set[str] = set()
        #: Surfaces the block being read created, and has sent the renderer.
        self._block_created: set[str] = set()

    # -- feeding ---------------------------------------------------------------

    def feed(self, chunk: str) -> list[tuple]:
        self.raw.append(chunk)
        try:
            parts = self.stream.feed(chunk)
        except Exception as error:  # noqa: BLE001 - the stream has ended; say why
            return self._ended(error)
        return self._read(parts)

    def close(self) -> list[tuple]:
        try:
            parts = self.stream.close()
        except Exception as error:  # noqa: BLE001
            return self._ended(error, closing=True)
        events = self._read(parts)
        said, fenced = self.gate.flush()
        if said:
            events.append(("text", said))
        events.extend(self._fenced(fenced))
        return events

    @property
    def source(self) -> str:
        return "".join(self.raw)

    def _ended(self, error: Exception, closing: bool = False) -> list[tuple]:
        events = self._read(list(getattr(error, "partial_results", None) or []))
        removed, note = self._withdraw_block()
        events.extend(removed)
        events.append(("rejected", _explained(str(error)) + note, self._last_block()))
        if not closing:
            self.stream = self.processor.open_stream(
                wrapped=True, state=self.canvas.drafted, after_rejected_block="continue"
            )
        return events

    def _last_block(self) -> str:
        text = self.source
        start = text.rfind("<a2ui>")
        if start < 0:
            return text[-2000:]
        end = text.find("</a2ui>", start)
        return text[start : end + len("</a2ui>") if end >= 0 else len(text)]

    # -- parts -----------------------------------------------------------------

    def _read(self, parts: Iterable[Any]) -> list[tuple]:
        events: list[tuple] = []
        for part in parts:
            if isinstance(part, TextPart):
                said, fenced = self.gate.feed(part.text)
                if said:
                    events.append(("text", said))
                events.extend(self._fenced(fenced))
            elif isinstance(part, ErrorPart):
                if self._refused is None:
                    removed, note = self._withdraw_block()
                    events.extend(removed)
                    events.append((
                        "rejected",
                        _explained(str(part.error)) + note,
                        self._last_block(),
                    ))
                self._block_created.clear()
                self._refused = None
            elif isinstance(part, A2uiPart):
                events.extend(self._drawn(part))
        if not self.stream.is_in_block:
            self._refused = None
            self._block_created.clear()
        return events

    def _withdraw_block(self) -> tuple[list[tuple], str]:
        """Takes back what a refused block had already put on screen.

        A block streams: its surface is created and its first components are
        drawn before a later one is read. When the SDK refuses that later one,
        the half-drawn surface would stay on the renderer and in both mirrors,
        so the corrected block the model writes next, which creates it again,
        was refused in turn as "already exists" and the turn ended on half a
        form. A surface this block created goes, everywhere, and the model is
        told so. A surface that existed before the block keeps what it had: an
        update fixes that.
        """
        events: list[tuple] = []
        gone = sorted(
            each
            for each in self._block_created
            if self.canvas.wire.get_surface(each) is not None
        )
        self._block_created.clear()
        if not gone:
            return events, ""
        self.canvas.drop(gone)
        for each in gone:
            self.drawn.discard(each)
            events.append(("ui", each, [delete_surface(each)]))
        names = ", ".join(f'"{each}"' for each in gone)
        return events, f" Surface {names} was removed; draw it again whole."

    def _drawn(self, part: A2uiPart) -> list[tuple]:
        written = to_message_dicts(part.a2ui)
        targets = [surface_of(message) for message in written]
        surface_id = next((target for target in targets if target), self.surface_id)
        if self._refused is not None and surface_id == self._refused:
            return []

        new = [
            message["createSurface"]["surfaceId"]
            for message in written
            if "createSurface" in message
        ]
        for created in new:
            if created not in self.creatable:
                # The whole part is refused, so every surface it created goes
                # from the draft: the renderer is sent none of them.
                for drafted in new:
                    if self.canvas.wire.get_surface(drafted) is None:
                        self._forget_draft(drafted)
                self._refused = created
                return [(
                    "rejected",
                    (
                        f'This turn draws into "{self.surface_id}", or updates the'
                        f' standing panels; "{created}" is not one of them. Write the'
                        f' block again with surface("{self.surface_id}") or no'
                        " surface()."
                    ),
                    self._last_block(),
                )]

        try:
            expanded = to_message_dicts(EXPANDER.transform_to_transport(part.a2ui))
            left = sorted({
                str(component.get("component"))
                for message in expanded
                for component in components_of(message)[1]
                if component.get("component") in MACRO_NAMES
            })
            if left:
                raise ValueError(
                    f"{', '.join(left)} could not be expanded with the arguments given;"
                    " check them against the signature."
                )
            self.canvas.wire.apply(expanded)
        except Exception as error:  # noqa: BLE001 - refused here, told to the model
            return self._refuse(surface_id, new, str(error))

        # A block may draw more than one surface (the panel and a card): each
        # is drawn this turn, gets its own data, and goes out as its own event.
        drawn = list(
            dict.fromkeys(surface_of(message) or surface_id for message in expanded)
        )
        self._block_created.update(new)
        self.drawn.update(drawn)
        gained = self.canvas.observe(expanded)
        data = self.canvas.provide(self.values, gained) if gained else []
        by_surface: dict[str, list[dict[str, Any]]] = {each: [] for each in drawn}
        for message in [*expanded, *data]:
            by_surface.setdefault(surface_of(message) or surface_id, []).append(message)
        return [
            ("ui", each, messages) for each, messages in by_surface.items() if messages
        ]

    def _refuse(self, surface_id: str, created: list[str], reason: str) -> list[tuple]:
        """A block the wire refused after the draft accepted it.

        The two mirrors must agree, so the surface goes from both. If the
        renderer already holds part of it, it is deleted there too, and the
        model is asked to draw it again whole.
        """
        self._refused = surface_id
        events: list[tuple] = []
        for other in created:
            if other != surface_id and self.canvas.wire.get_surface(other) is None:
                self._forget_draft(other)
        if surface_id in created or self.canvas.wire.get_surface(surface_id) is None:
            self._forget_draft(surface_id)
        else:
            self.canvas.drop([surface_id])
            events.append(("ui", surface_id, [delete_surface(surface_id)]))
            reason += f' Surface "{surface_id}" was removed; draw it again whole.'
        events.append(("rejected", reason, self._last_block()))
        return events

    def _forget_draft(self, surface_id: str) -> None:
        drafted = self.canvas.drafted
        if drafted is not None and drafted.get_surface(surface_id) is not None:
            drafted.apply(delete_surface(surface_id))

    def _fenced(self, fenced: list[Fenced]) -> list[tuple]:
        return [
            (
                "rejected",
                (
                    "That was not an <a2ui> block, so nothing was drawn. Write the "
                    "surface as A2UI Express inside <a2ui> and </a2ui>."
                ),
                block.source[:2000],
            )
            for block in fenced
            if block.looks_like_a_surface
        ]


_EXISTS = re.compile(r"Surface (\S+) already exists")


def _explained(reason: str) -> str:
    """The SDK's reason, with how to fix it when the fix is always the same."""
    found = _EXISTS.search(reason)
    if found:
        surface_id = found.group(1).strip("'\".")
        return (
            f"{reason} It is on screen already, so do not create it again: to change"
            " it, "
            f'write surface("{surface_id}", update=true) and only the components that'
            " change. "
            "If nothing about it needs to change, leave it out."
        )
    return reason


# --------------------------------------------------------------------------
# Prose that is not prose
# --------------------------------------------------------------------------


@dataclass
class Fenced:
    """A fenced block, or a run of component markup, kept out of the prose."""

    source: str

    @property
    def looks_like_a_surface(self) -> bool:
        return bool(_SURFACE_SHAPED.search(self.source))


#: A surface written as JSON or JSX instead of Express.
_SURFACE_SHAPED = re.compile(
    r'"(?:components|call|surfaceId|surface|root|catalog|catalogId)"\s*:'
    r"|<\s*[A-Z][A-Za-z0-9]*(?:\s|/?>)"
)
_MARKUP_OPENS = re.compile(r"<\s*[A-Z]")


class FenceGate:
    """Keeps fenced blocks and component markup out of the transcript.

    Streamed text splits anywhere, so up to two backticks, or a trailing `<`,
    are held back until the next chunk says what they were.
    """

    def __init__(self) -> None:
        self._inside = False
        self._carry = ""
        self._block: list[str] = []
        self._markup = False
        self._markup_src: list[str] = []
        self._edge = ""

    def feed(self, delta: str) -> tuple[str, list[Fenced]]:
        if self._markup:
            self._markup_src.append(delta)
            return "", []
        buffer = self._carry + delta
        self._carry = ""
        out: list[str] = []
        closed: list[Fenced] = []
        while buffer:
            marker = buffer.find("```")
            if marker == -1:
                keep = next((size for size in (2, 1) if buffer.endswith("`" * size)), 0)
                body, self._carry = (
                    buffer[: len(buffer) - keep],
                    buffer[len(buffer) - keep :],
                )
                (self._block if self._inside else out).append(body)
                break
            before, buffer = buffer[:marker], buffer[marker + 3 :]
            (self._block if self._inside else out).append(before)
            if self._inside:
                closed.append(Fenced("".join(self._block)))
                self._block = []
            self._inside = not self._inside
        return self._without_markup("".join(out)), closed

    def _without_markup(self, said: str) -> str:
        said, self._edge = self._edge + said, ""
        if not said:
            return ""
        found = _MARKUP_OPENS.search(said)
        if found:
            self._markup = True
            self._markup_src.append(said[found.start() :])
            return said[: found.start()]
        if said.rstrip().endswith("<"):
            keep = len(said) - said.rindex("<")
            self._edge = said[-keep:]
            return said[:-keep]
        return said

    def flush(self) -> tuple[str, list[Fenced]]:
        if self._markup:
            block = Fenced("".join(self._markup_src))
            self.__init__()
            return "", [block]
        tail, self._carry = self._edge + self._carry, ""
        self._edge = ""
        if self._inside:
            self._block.append(tail)
            block = Fenced("".join(self._block))
            self.__init__()
            return "", [block]
        return tail, []


#: DeepSeek's leaked tool-call markup: `<｜｜DSML｜｜ calls>` and friends,
#: where the bar is the fullwidth vertical line (U+FF5C).
_DSML_TAG = re.compile(r"<\s*(/)?\s*\uFF5C{1,2}\s*DSML\s*\uFF5C{1,2}\s*([^>]*)>")
_DSML_CLOSE_INVOKE = re.compile(
    r"<\s*/\s*\uFF5C{1,2}\s*DSML\s*\uFF5C{1,2}\s*invoke\s*>"
)
_DSML_INVOKE_A2UI = re.compile(r"""name\s*=\s*(?:"a2ui"|'a2ui')""")


def _could_start_dsml(tail: str) -> bool:
    """Whether [tail], which starts with `<`, may still grow into a DSML tag."""
    if not tail.startswith("<"):
        return False
    rest = tail[1:].removeprefix("/").lstrip(" ")
    bars = 0
    while bars < len(rest) and rest[bars] == "\uFF5C":
        bars += 1
    if bars > 2:
        return False
    rest = rest[bars:].lstrip(" ")
    if not rest:
        return True
    if len(rest) >= 4:
        if not rest.startswith("DSML"):
            return False
        return ">" not in rest[4:]
    return "DSML".startswith(rest)


class DsmlGate:
    """Drops DeepSeek's leaked tool-call markup (DSML) from streamed text.

    With tool calls disabled for a round (`tool_choice="none"`), DeepSeek
    V3.2+ sometimes writes its internal tool-call markup into the reply text
    instead of calling a tool:

        <｜｜DSML｜｜ calls>
        <｜｜DSML｜｜ invoke name="a2ui">
        surface("inline-5")
        root = Text("...")
        </｜｜DSML｜｜ invoke>
        </｜｜DSML｜｜ calls>

    The markup is not for the person to read: it is dropped. An `a2ui`
    invoke's body is the Express block the model meant to write, so it is
    handed on as an <a2ui> block for the normal Drawing to validate and draw.
    """

    def __init__(self) -> None:
        self._buf = ""
        self._capture: list[str] | None = None
        self._in_dsml = False

    def feed(self, delta: str) -> list[str]:
        self._buf += delta
        out: list[str] = []
        while self._buf:
            if self._capture is not None:
                found = _DSML_CLOSE_INVOKE.search(self._buf)
                if found is None:
                    hold = self._tail_to_hold()
                    take = len(self._buf) - hold
                    if take <= 0:
                        break
                    self._capture.append(self._buf[:take])
                    self._buf = self._buf[take:]
                    break
                self._capture.append(self._buf[: found.start()])
                body = "".join(self._capture).strip()
                self._capture = None
                self._buf = self._buf[found.end() :]
                if body:
                    out.append(f"<a2ui>\n{body}\n</a2ui>")
                continue
            match = _DSML_TAG.search(self._buf)
            if match is not None:
                before = self._buf[: match.start()]
                if before and not self._in_dsml:
                    out.append(before)
                self._buf = self._buf[match.end() :]
                self._tag(match)
                continue
            hold = self._tail_to_hold()
            take = len(self._buf) - hold
            if take > 0:
                if not self._in_dsml:
                    out.append(self._buf[:take])
                self._buf = self._buf[take:]
            break
        return out

    def flush(self) -> list[str]:
        out: list[str] = []
        buf, self._buf = self._buf, ""
        if self._capture is not None:
            body = ("".join(self._capture) + buf).strip()
            self._capture = None
            if body:
                out.append(f"<a2ui>\n{body}\n</a2ui>")
            return out
        if not self._in_dsml:
            index = buf.rfind("<")
            if index >= 0 and _could_start_dsml(buf[index:]):
                buf = buf[:index]  # an incomplete DSML tag at the very end
            if buf:
                out.append(buf)
        return out

    def _tail_to_hold(self) -> int:
        """How many trailing characters might still become a DSML tag."""
        index = self._buf.rfind("<")
        if index < 0:
            return 0
        return len(self._buf) - index if _could_start_dsml(self._buf[index:]) else 0

    def _tag(self, match: re.Match[str]) -> None:
        closing = match.group(1) is not None
        words = match.group(2).strip().split(None, 1)
        name = words[0].lower() if words else ""
        attrs = words[1] if len(words) > 1 else ""
        if closing:
            if name in ("invoke", "calls") and self._capture is None:
                self._in_dsml = False
            return
        if name in ("calls", "invoke"):
            self._in_dsml = True
        if name == "invoke" and _DSML_INVOKE_A2UI.search(attrs):
            self._capture = []


__all__ = [
    "STANDING_SURFACES",
    "Canvas",
    "Drawing",
    "DsmlGate",
    "FenceGate",
    "delete_surface",
    "surface_of",
    "update_data",
]
