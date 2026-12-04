"""Load a trained checkpoint and answer questions."""
from __future__ import annotations

from pathlib import Path

import torch

from .model import GPT, GPTConfig
from .tokenizer import END, encode_example, load_tokenizer

DEFAULT_DIR = Path(__file__).resolve().parents[1] / "checkpoints"


class ProjectBot:
    def __init__(self, ckpt_dir: str | Path = DEFAULT_DIR):
        ckpt_dir = Path(ckpt_dir)
        state = torch.load(ckpt_dir / "model.pt", map_location="cpu", weights_only=True)
        self.model = GPT(GPTConfig(**state["config"]))
        self.model.load_state_dict({k: v.float() for k, v in state["model"].items()})
        self.model.eval()
        self.tok = load_tokenizer(ckpt_dir / "tokenizer.json")
        self.end_id = self.tok.token_to_id(END)

    def answer(self, question: str, temperature: float = 0.0, max_new_tokens: int = 200) -> str:
        ids, _ = encode_example(self.tok, question)
        budget = self.model.cfg.block_size - len(ids)
        if budget <= 0:
            return "Your question is too long for me."
        out = self.model.generate(torch.tensor([ids]), min(max_new_tokens, budget),
                                  stop_id=self.end_id, temperature=temperature, top_k=20)
        new = [t for t in out[0, len(ids):].tolist() if t != self.end_id]
        return self.tok.decode(new).strip()
