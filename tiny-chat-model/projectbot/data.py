"""Parse the Mega Project List README and turn it into chat training data.

Every example is a (question, answer) pair. Questions are produced from
phrasing templates; the templates are split into a TRAIN set and a held-out
EVAL set so evaluation measures whether the model copes with phrasings it
never saw during training.
"""
from __future__ import annotations

import random
import re
from dataclasses import dataclass
from pathlib import Path

REPO_README = Path(__file__).resolve().parents[2] / "README.md"


@dataclass
class Project:
    title: str
    category: str
    description: str


def _clean(text: str) -> str:
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)  # markdown links -> text
    text = text.replace("*", "").replace("’", "'").replace("“", '"').replace("”", '"')
    return re.sub(r"\s+", " ", text).strip()


def parse_projects(readme: Path = REPO_README) -> list[Project]:
    lines = readme.read_text(encoding="utf-8").splitlines()
    projects: list[Project] = []
    category = None
    for i, line in enumerate(lines):
        nxt = lines[i + 1] if i + 1 < len(lines) else ""
        if line.strip() and re.fullmatch(r"-{3,}", nxt.strip()):
            category = line.strip()
            continue
        if category is None or re.fullmatch(r"-{3,}", line.strip()) or not line.strip():
            continue
        m = re.match(r"^\*\*(.+?)\*\*\s*-?\s*(.*)$", line)
        if m:
            projects.append(Project(_clean(m.group(1)), category, _clean(m.group(2))))
        elif projects and projects[-1].category == category:
            projects[-1].description = _clean(projects[-1].description + " " + line)
    return projects


# ---------------------------------------------------------------- templates
DESCRIBE_TRAIN = [
    "What is {t}?", "what is the {t} project?", "Tell me about {t}.", "Describe {t}.",
    "Explain the {t} project.", "{t}?", "What do I build for {t}?", "Can you describe {t}?",
    "What's {t} about?", "Give me details on {t}.", "info on {t}", "What does the {t} project involve?",
]
DESCRIBE_EVAL = ["Could you explain {t} to me?", "I'd like to know about {t}.", "What should {t} do?"]

CATEGORY_TRAIN = [
    "Which category is {t} in?", "What category does {t} belong to?", "{t} is under which section?",
    "Where is {t} listed?", "category of {t}?", "In what section can I find {t}?",
    "What kind of project is {t}?", "Which area is {t} in?", "What type of project is {t}?",
    "{t} belongs to which part of the list?", "Which category has {t}?", "What topic is {t} under?",
]
CATEGORY_EVAL = ["Which section has {t}?", "What group is {t} part of?"]

LIST_TRAIN = [
    "List the {c} projects.", "What projects are in {c}?", "Show me {c} projects.",
    "Which projects are under {c}?", "{c} projects?", "Give me all {c} projects.",
    "What is in the {c} category?", "What projects does {c} have?", "{c} list please",
]
SUGGEST_TRAIN = ["Suggest a {c} project.", "Recommend something for {c}.", "Give me a {c} idea.",
                 "I want to practice {c}. What should I build?", "Pick a {c} project for me."]
SUGGEST_EVAL = ["Any good {c} project to start with?"]
LIST_EVAL = ["What can I build in the {c} category?", "Name the projects in {c}."]

CATS_TRAIN = ["What categories are there?", "List the categories.", "What sections does the list have?",
              "Show me all categories.", "categories?"]
CATS_EVAL = ["Which topics does the project list cover?"]

SMALLTALK_TRAIN = {
    "greet": (["Hi", "Hello", "hey", "Hello there!", "Good morning", "hi bot"],
              "Hi! I'm ProjectBot. Ask me about any project or category in the Mega Project List."),
    "help": (["What can you do?", "help", "How do I use you?", "What do you know?"],
             "I know the Mega Project List. Ask me what a project is, which category it is in, "
             "or which projects a category has."),
    "who": (["Who are you?", "What are you?", "Are you a bot?"],
            "I'm ProjectBot, a small language model trained from scratch on the Mega Project List."),
    "thanks": (["Thanks", "thank you", "Thanks a lot!", "cheers"], "You're welcome! Happy building."),
    "bye": (["Bye", "goodbye", "see you", "quit"], "Goodbye! Good luck with your project."),
    "unknown": (["What's the weather today?", "Who won the football match?", "Tell me a joke",
                 "What is the capital of France?", "How do I cook pasta?", "What's the stock price of Apple?",
                 "What's the weather in London?", "Who is the president?", "How old are you?",
                 "What is love?", "Translate hello to Spanish", "What is 2 plus 2?", "Write me a poem",
                 "Where is the nearest pharmacy?", "Is it going to rain tomorrow?", "What is the meaning of life?",
                 "Recommend a movie", "How tall is Mount Everest?", "What's your favorite color?",
                 "Book me a flight to Rome", "Who wrote Hamlet?", "What is the capital of Japan?"],
                "Sorry, I only know about the Mega Project List. Try asking about a project or a category."),
}
SMALLTALK_EVAL = {"greet": ["Hey there"], "help": ["What are you able to do?"],
                  "thanks": ["Many thanks"],
                  "unknown": ["What time is it in Tokyo?", "What's the weather in Paris?", "Who painted the Mona Lisa?"]}


def describe_answer(p: Project) -> str:
    return f"{p.title} ({p.category}): {p.description}"


def category_answer(p: Project) -> str:
    return f"{p.title} is in the {p.category} category."


def list_answer(cat: str, projects: list[Project]) -> str:
    return f"{cat} projects: " + "; ".join(p.title for p in projects if p.category == cat) + "."


def suggest_answer(cat: str, projects: list[Project]) -> str:
    p = next(p for p in projects if p.category == cat)
    return f"Try {p.title}: {p.description}"


def categories(projects: list[Project]) -> list[str]:
    return list(dict.fromkeys(p.category for p in projects))


def _vary(name: str, rng: random.Random) -> str:
    r = rng.random()
    if r < 0.25:
        return name.lower()
    if r < 0.30 and len(name) > 6:  # small typo: drop one inner character
        k = rng.randrange(1, len(name) - 1)
        return name[:k] + name[k + 1:]
    return name


def build_examples(projects: list[Project], split: str = "train", seed: int = 0,
                   repeats: int = 3) -> list[tuple[str, str]]:
    """Return (question, answer) pairs. split='train' or 'eval' (held-out phrasings)."""
    rng = random.Random(seed)
    train = split == "train"
    reps = repeats if train else 1
    out: list[tuple[str, str]] = []
    cats = categories(projects)
    for p in projects:
        for tpl in (DESCRIBE_TRAIN if train else DESCRIBE_EVAL):
            for _ in range(reps):
                out.append((tpl.format(t=_vary(p.title, rng) if train else p.title), describe_answer(p)))
        for tpl in (CATEGORY_TRAIN if train else CATEGORY_EVAL):
            for _ in range(reps):
                out.append((tpl.format(t=_vary(p.title, rng) if train else p.title), category_answer(p)))
    for c in cats:
        for tpl in (LIST_TRAIN if train else LIST_EVAL):
            for _ in range(reps * 2):
                out.append((tpl.format(c=_vary(c, rng) if train else c), list_answer(c, projects)))
        for tpl in (SUGGEST_TRAIN if train else SUGGEST_EVAL):
            for _ in range(reps):
                out.append((tpl.format(c=_vary(c, rng) if train else c), suggest_answer(c, projects)))
    for q in (CATS_TRAIN if train else CATS_EVAL):
        for _ in range(reps * 3):
            out.append((q, "Categories: " + ", ".join(cats) + "."))
    for key, (qs, ans) in SMALLTALK_TRAIN.items():
        for q in (qs if train else SMALLTALK_EVAL.get(key, [])):
            for _ in range(reps * 3):
                out.append((q, ans))
    rng.shuffle(out)
    return out
