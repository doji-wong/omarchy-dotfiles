"""Prompt classifier distinguishing desktop/Cowork action tasks from quick Q&A prompts."""

from __future__ import annotations

import re

POLITE_PREFIXES = (
    "can you ",
    "could you ",
    "would you ",
    "will you ",
    "please ",
    "pls ",
    "i need you to ",
    "i want you to ",
    "help me ",
)

DESKTOP_COMMAND_PREFIXES = (
    "open ",
    "open up ",
    "launch ",
    "start ",
    "activate ",
    "switch to ",
    "go to ",
    "bring up ",
    "bring me to ",
    "fetch ",
    "grab ",
    "pull ",
    "drag ",
    "highlight ",
    "focus ",
    "click ",
    "click on ",
    "double click ",
    "double-click ",
    "select ",
    "press ",
    "hit ",
    "send ",
    "use shortcut ",
    "scroll ",
    "page ",
    "type ",
    "enter ",
    "input ",
    "fill ",
    "clear ",
    "set ",
    "move ",
    "resize ",
    "find ",
    "search ",
    "look up ",
    "google ",
    "visit ",
    "play music",
    "start music",
    "resume music",
    "pause music",
    "pause playback",
    "stop music",
    "stop playback",
    "play pause",
    "play/pause",
    "toggle music",
    "toggle playback",
    "next song",
    "next track",
    "skip song",
    "skip track",
    "close ",
    "quit ",
    "exit ",
    "maximize",
    "maximise",
    "fullscreen",
    "full screen",
    "workspace ",
    "volume",
    "mute",
    "unmute",
    "louder",
    "quieter",
    "turn up",
    "turn down",
    "turn the volume",
    "turn it up",
    "turn it down",
    "raise volume",
    "raise the volume",
    "lower volume",
    "lower the volume",
    "previous song",
    "previous track",
    "last song",
    "last track",
)

COWORK_ACTION_PREFIXES = (
    "create ",
    "make ",
    "write ",
    "edit ",
    "update ",
    "fix ",
    "refactor ",
    "organize ",
    "clean up ",
    "sort ",
    "rename ",
    "copy ",
    "build ",
    "run ",
    "execute ",
    "install ",
    "check ",
    "audit ",
    "review ",
    "draft ",
    "generate ",
    "save ",
    "export ",
    "convert ",
    "download ",
    "summarize ",
    "summarise ",
)

OBSERVATION_PHRASES = (
    "what is on my screen",
    "what's on my screen",
    "whats on my screen",
    "what am i looking at",
    "what windows are open",
    "what apps are open",
    "what is open",
    "which windows",
    "list windows",
    "list apps",
    "read my screen",
    "read the screen",
    "look at my screen",
    "look at the screen",
    "describe my screen",
    "describe this window",
)


def normalize_agent_text(text: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9\s\+\._-]+", " ", (text or "").lower())
    return re.sub(r"\s+", " ", cleaned).strip()


def strip_wake_prefix(prompt: str) -> str:
    value = normalize_agent_text(prompt)
    value = re.sub(r"^(hey|hi|hello)\s+aspi\s+", "", value)
    value = re.sub(r"^(please|pls)\s+", "", value)
    for prefix in POLITE_PREFIXES:
        if value.startswith(prefix):
            value = value[len(prefix) :].strip()
            break
    return value


def is_desktop_observation_prompt(prompt: str) -> bool:
    norm = strip_wake_prefix(prompt)
    if not norm:
        return False
    if any(norm == p or norm.startswith(p + " ") or p in norm for p in OBSERVATION_PHRASES):
        return True
    mentions_context = any(
        tok in norm
        for tok in (
            "screen",
            "desktop",
            "window",
            "active app",
            "current app",
            "frontmost",
            "currently playing",
        )
    )
    if not mentions_context:
        return False
    return any(
        v in norm
        for v in ("what is", "what are", "what s", "whats", "see", "look", "read", "describe", "summarize", "inspect", "which")
    )


def classify_prompt(prompt: str) -> str:
    """Return 'command' for desktop/Cowork tasks or 'answer' for quick Q&A."""
    norm = strip_wake_prefix(prompt)
    if not norm:
        return "answer"
    if is_desktop_observation_prompt(norm):
        return "command"
    if any(norm.startswith(p) for p in DESKTOP_COMMAND_PREFIXES):
        return "command"
    if any(norm.startswith(p) for p in COWORK_ACTION_PREFIXES):
        return "command"
    first = norm.split(" ", 1)[0]
    if first in ("ctrl", "control", "cmd", "command", "alt", "super", "shift") or "+" in first:
        return "command"
    return "answer"


# ---------------------------------------------------------------------------
# Tier triage: how much agent machinery a request needs.
#   answer -> a question; no desktop context, short timeout
#   quick  -> one goal on the desktop or machine; light context, fresh session
#   task   -> several steps, files, or work across apps; full context, plan + verify
# The agent can still self-escalate from quick to the task method (see prompts/tiers/quick.md).
# ---------------------------------------------------------------------------

# Cowork verbs that almost always mean multi-step work on files or the system.
HEAVY_COWORK_PREFIXES = (
    "create ",
    "write ",
    "edit ",
    "update ",
    "fix ",
    "refactor ",
    "organize ",
    "organise ",
    "clean up ",
    "sort ",
    "rename ",
    "build ",
    "install ",
    "audit ",
    "draft ",
    "generate ",
    "export ",
    "convert ",
    "download ",
    "set up ",
    "setup ",
    "configure ",
    "debug ",
    "compare ",
    "research ",
    "plan ",
)

# Cowork verbs that are often one-shot ("check the time", "summarize this page").
LIGHT_COWORK_PREFIXES = (
    "check ",
    "review ",
    "run ",
    "execute ",
    "save ",
    "copy ",
    "make ",
    "summarize ",
    "summarise ",
    "show ",
    "tell me ",
    "remember ",
)

SEQUENCE_RE = re.compile(
    r"\b(then|after that|afterwards|and also|followed by|once (?:it|that|you|done)|when (?:it|that|you)(?: s| are| re| is)? (?:done|finished))\b"
)

FILE_REF_RE = re.compile(
    r"(?:(?:^|\s)~?/\S)"
    r"|\b(?:files?|folders?|director(?:y|ies)|projects?|repo|repos|repository|codebase|scripts?|documents?|downloads|pictures|photos|screenshots)\b"
    r"|\.(?:pdf|md|txt|py|js|ts|json|csv|docx?|xlsx?|pptx?|png|jpe?g|sh|toml|ya?ml|conf|lua)\b"
)

MACHINE_RE = re.compile(
    r"\b(?:my (?:computer|machine|system|laptop|pc|desktop)|disk|battery|wifi|wi fi|bluetooth|cpu|ram|memory usage|installed|uptime|ip address|clipboard)\b"
)

VISUAL_PREFIXES = (
    "click ",
    "click on ",
    "double click ",
    "double-click ",
    "select ",
    "type ",
    "enter ",
    "input ",
    "fill ",
    "clear ",
    "scroll ",
    "drag ",
    "find ",
    "read ",
    "highlight ",
    "summarize ",
    "summarise ",
)

VISUAL_WORDS_RE = re.compile(
    r"\b(?:button|this page|this tab|current tab|active tab|this window|this app|on screen|the screen|my screen|this field|text box|this link|that link|this menu|that menu|dialog|popup)\b"
)

_CLAUSE_SPLIT_RE = re.compile(r"\s*(?:,|;|\band\b|\bthen\b|\balso\b|\bafter that\b)\s*")

# Extra verbs that start a clause inside a compound request but are not top-level command prefixes.
CLAUSE_VERBS = (
    "play ",
    "pause ",
    "list ",
    "tell ",
    "email ",
    "message ",
    "post ",
    "add ",
    "delete ",
    "remove ",
    "put ",
    "turn ",
    "change ",
    "take ",
    "paste ",
    "reply ",
    "upload ",
    "attach ",
    "share ",
    "read ",
)

_ALL_ACTION_PREFIXES = (
    DESKTOP_COMMAND_PREFIXES + COWORK_ACTION_PREFIXES + HEAVY_COWORK_PREFIXES + LIGHT_COWORK_PREFIXES + CLAUSE_VERBS
)


def _starts_with_any(text: str, prefixes: tuple[str, ...]) -> bool:
    # Prefixes without a trailing space ("mute", "volume") must still match whole words only.
    for p in prefixes:
        if text.startswith(p) and (p.endswith(" ") or len(text) == len(p) or not text[len(p)].isalnum()):
            return True
    return False


def action_clauses(prompt: str) -> list[str]:
    """Clauses of a prompt that begin with an action verb (split on commas, 'and', 'then', ...)."""
    # Split before normalizing: normalize_agent_text drops the commas we split on.
    raw = (prompt or "").lower().replace(";", ",")
    clauses = [_tier_norm(c) for c in _CLAUSE_SPLIT_RE.split(raw) if c and c.strip()]
    return [c for c in clauses if c and _starts_with_any(c, _ALL_ACTION_PREFIXES)]


def _tier_norm(prompt: str) -> str:
    norm = strip_wake_prefix(prompt)
    # "can you please open ..." keeps "please" after the first polite prefix is removed.
    return re.sub(r"^(?:please|pls|kindly)\s+", "", norm)


def classify_tier(prompt: str) -> str:
    """Return 'answer', 'quick' or 'task' for a prompt that missed the instant fast path."""
    norm = _tier_norm(prompt)
    if not norm:
        return "answer"
    words = norm.split()
    clauses = action_clauses(prompt)

    if SEQUENCE_RE.search(norm) or len(clauses) >= 3:
        return "task"
    if is_desktop_observation_prompt(norm):
        return "quick" if len(words) <= 18 else "task"
    if _starts_with_any(norm, HEAVY_COWORK_PREFIXES):
        return "task"
    # A later clause with a heavy verb ("open firefox and write an email") makes it multi-step.
    if any(_starts_with_any(c, HEAVY_COWORK_PREFIXES) for c in clauses[1:]):
        return "task"
    file_ref = bool(FILE_REF_RE.search(norm))
    if _starts_with_any(norm, LIGHT_COWORK_PREFIXES):
        return "task" if (file_ref and len(words) > 6) or len(words) > 14 else "quick"
    if len(words) > 18:
        return "task"
    if classify_prompt(norm) == "command":
        return "quick"
    # Questions about this machine need a tool call or two, not a full task.
    if file_ref or MACHINE_RE.search(norm):
        return "quick"
    return "answer"


def needs_visual_context(prompt: str) -> bool:
    """True when the agent will likely need a screenshot + accessibility tree to act."""
    norm = _tier_norm(prompt)
    if not norm:
        return False
    if is_desktop_observation_prompt(norm):
        return True
    if _starts_with_any(norm, VISUAL_PREFIXES):
        return True
    return bool(VISUAL_WORDS_RE.search(norm))


# Short replies that only make sense as a continuation of the previous task
# ("yes", "go ahead", "the second one", "also rename the other one").
FOLLOW_UP_REPLY_RE = re.compile(
    r"^(?:yes|yeah|yep|yup|sure|ok|okay|alright|go ahead|go for it|do it|proceed|continue|confirm(?:ed)?|"
    r"no|nope|don t|dont|cancel(?: that| it)?|never mind|nevermind|stop|skip(?: it| that)?|"
    r"you choose|you pick|pick one|anything|whatever you want|surprise me|"
    r"not available|unavailable|broken|doesn t work|doesnt work|didn t work|didnt work|try another|another one|"
    r"the (?:first|second|third|fourth|last|other) one|both(?: of them)?|neither|all of them|that one|this one)\b"
)
FOLLOW_UP_LEAD_RE = re.compile(
    r"^(?:and|also|now|then|what about|how about|instead|but|change it|switch it|replace it|make it)\b"
)


def is_follow_up_reply(prompt: str) -> bool:
    """True for a short reply that continues the previous request rather than starting a new one."""
    norm = _tier_norm(prompt)
    if not norm:
        return False
    words = len(norm.split())
    if FOLLOW_UP_REPLY_RE.match(norm) and words <= 8:
        return True
    return bool(FOLLOW_UP_LEAD_RE.match(norm)) and words <= 14
