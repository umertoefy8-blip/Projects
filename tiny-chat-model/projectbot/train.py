"""Train ProjectBot from scratch.  Usage: python -m projectbot.train [--steps N]"""
from __future__ import annotations

import argparse
import json
import math
import random
import time
from pathlib import Path

import torch

from .data import build_examples, parse_projects
from .model import GPT, GPTConfig
from .tokenizer import PAD, encode_example, train_tokenizer

ROOT = Path(__file__).resolve().parents[1]


def make_batch(encoded, pad_id, idx):
    rows = [encoded[i] for i in idx]
    T = max(len(ids) for ids, _ in rows) - 1
    x = torch.full((len(rows), T), pad_id, dtype=torch.long)
    y = torch.full((len(rows), T), pad_id, dtype=torch.long)
    m = torch.zeros((len(rows), T))
    for r, (ids, mask) in enumerate(rows):
        n = len(ids) - 1
        x[r, :n] = torch.tensor(ids[:-1])
        y[r, :n] = torch.tensor(ids[1:])
        m[r, :n] = torch.tensor(mask[1:], dtype=torch.float)
    return x, y, m


@torch.no_grad()
def eval_loss(model, encoded, pad_id, bs=64):
    model.eval()
    tot, n = 0.0, 0
    for s in range(0, len(encoded), bs):
        x, y, m = make_batch(encoded, pad_id, range(s, min(s + bs, len(encoded))))
        _, loss = model(x, y, m)
        tot += loss.item() * len(x)
        n += len(x)
    model.train()
    return tot / n


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--steps", type=int, default=3000)
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--lr", type=float, default=1e-3)
    ap.add_argument("--n_layer", type=int, default=4)
    ap.add_argument("--n_embd", type=int, default=256)
    ap.add_argument("--n_head", type=int, default=4)
    ap.add_argument("--vocab", type=int, default=2048)
    ap.add_argument("--out", default=str(ROOT / "checkpoints"))
    ap.add_argument("--seed", type=int, default=1337)
    args = ap.parse_args(argv)

    random.seed(args.seed)
    torch.manual_seed(args.seed)
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    projects = parse_projects()
    train = build_examples(projects, "train", seed=args.seed)
    held = build_examples(projects, "eval", seed=args.seed)
    tok = train_tokenizer([f"{q} {a}" for q, a in train], args.vocab)
    tok.save(str(out / "tokenizer.json"))
    pad_id = tok.token_to_id(PAD)
    enc_train = [encode_example(tok, q, a) for q, a in train]
    enc_held = [encode_example(tok, q, a) for q, a in held]

    cfg = GPTConfig(vocab_size=tok.get_vocab_size(), block_size=256, n_layer=args.n_layer,
                    n_head=args.n_head, n_embd=args.n_embd)
    model = GPT(cfg)
    print(f"{len(projects)} projects | {len(train)} train / {len(held)} held-out examples | "
          f"{model.num_params()/1e6:.2f}M params")

    decay = [p for n, p in model.named_parameters() if p.dim() >= 2]
    no_decay = [p for n, p in model.named_parameters() if p.dim() < 2]
    opt = torch.optim.AdamW([{"params": decay, "weight_decay": 0.1},
                             {"params": no_decay, "weight_decay": 0.0}], lr=args.lr, betas=(0.9, 0.95))
    warmup = max(1, args.steps // 20)

    def lr_at(step):
        if step < warmup:
            return args.lr * (step + 1) / warmup
        prog = (step - warmup) / max(1, args.steps - warmup)
        return args.lr * (0.1 + 0.9 * 0.5 * (1 + math.cos(math.pi * prog)))

    log = []
    order: list[int] = []
    t0 = time.time()
    model.train()
    for step in range(args.steps):
        if len(order) < args.batch:
            order += random.sample(range(len(enc_train)), len(enc_train))
        idx, order = order[:args.batch], order[args.batch:]
        x, y, m = make_batch(enc_train, pad_id, idx)
        for g in opt.param_groups:
            g["lr"] = lr_at(step)
        _, loss = model(x, y, m)
        opt.zero_grad(set_to_none=True)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        opt.step()
        if step % 250 == 0 or step == args.steps - 1:
            hl = eval_loss(model, enc_held, pad_id)
            log.append({"step": step, "train_loss": round(loss.item(), 4), "heldout_loss": round(hl, 4),
                        "elapsed_s": round(time.time() - t0, 1)})
            print(log[-1], flush=True)

    state = {"config": cfg.to_dict(), "model": {k: v.half() for k, v in model.state_dict().items()}}
    torch.save(state, out / "model.pt")
    (out / "train_log.json").write_text(json.dumps(log, indent=1))
    print(f"saved to {out}")


if __name__ == "__main__":
    main()
