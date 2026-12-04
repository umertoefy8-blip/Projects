"""Interactive chat.  Usage: python -m projectbot.chat  (or pass a question as arguments)"""
from __future__ import annotations

import argparse

from .inference import DEFAULT_DIR, ProjectBot


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("question", nargs="*")
    ap.add_argument("--ckpt", default=str(DEFAULT_DIR))
    ap.add_argument("--temperature", type=float, default=0.0)
    args = ap.parse_args(argv)
    bot = ProjectBot(args.ckpt)
    if args.question:
        print(bot.answer(" ".join(args.question), args.temperature))
        return
    print("ProjectBot ready. Type 'quit' to exit.")
    while True:
        try:
            q = input("you> ").strip()
        except (EOFError, KeyboardInterrupt):
            break
        if not q:
            continue
        print("bot>", bot.answer(q, args.temperature))
        if q.lower() in {"quit", "exit", "bye", "goodbye"}:
            break


if __name__ == "__main__":
    main()
