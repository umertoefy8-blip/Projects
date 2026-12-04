"""Evaluate a trained checkpoint on held-out question phrasings.

Metrics
  exact      generated answer == reference answer
  key_fact   for project questions: answer names the right project and category
             (for list/category/smalltalk questions: same as exact)
"""
from __future__ import annotations

import argparse
import json

from .data import build_examples, parse_projects
from .inference import DEFAULT_DIR, ProjectBot


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", default=str(DEFAULT_DIR))
    ap.add_argument("--split", default="eval", choices=["eval", "train"])
    ap.add_argument("--limit", type=int, default=0)
    args = ap.parse_args(argv)

    bot = ProjectBot(args.ckpt)
    projects = parse_projects()
    by_answer_prefix = {p.title: p for p in projects}
    examples = build_examples(projects, args.split, seed=7, repeats=1)
    if args.limit:
        examples = examples[:args.limit]
    exact = key = 0
    failures = []
    for q, ref in examples:
        got = bot.answer(q)
        e = got == ref
        k = e
        if not e:
            for title, p in by_answer_prefix.items():
                if ref.startswith(title + " ("):
                    k = got.startswith(f"{p.title} ({p.category})")
                elif ref.startswith(title + " is in"):
                    k = got == ref
        exact += e
        key += k
        if not e:
            failures.append({"q": q, "expected": ref[:120], "got": got[:120]})
    n = len(examples)
    report = {"split": args.split, "n": n, "exact_match": round(exact / n, 4),
              "key_fact_match": round(key / n, 4), "sample_failures": failures[:10]}
    print(json.dumps(report, indent=1))
    return report


if __name__ == "__main__":
    main()
