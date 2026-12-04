"""Byte-level BPE tokenizer trained on our own corpus."""
from __future__ import annotations

from pathlib import Path

from tokenizers import Tokenizer, decoders, models, pre_tokenizers, trainers

USER, BOT, END, PAD = "<|user|>", "<|bot|>", "<|end|>", "<|pad|>"
SPECIALS = [PAD, USER, BOT, END]


def train_tokenizer(texts: list[str], vocab_size: int = 2048) -> Tokenizer:
    tok = Tokenizer(models.BPE())
    tok.pre_tokenizer = pre_tokenizers.ByteLevel(add_prefix_space=False)
    tok.decoder = decoders.ByteLevel()
    trainer = trainers.BpeTrainer(vocab_size=vocab_size, special_tokens=SPECIALS,
                                  initial_alphabet=pre_tokenizers.ByteLevel.alphabet())
    tok.train_from_iterator(texts, trainer)
    return tok


def load_tokenizer(path: str | Path) -> Tokenizer:
    return Tokenizer.from_file(str(path))


def encode_example(tok: Tokenizer, question: str, answer: str | None = None):
    """Encode one turn. Returns (ids, loss_mask) where mask=1 on answer tokens."""
    prompt = tok.encode(f"{USER}{question.strip()}{BOT}").ids
    if answer is None:
        return prompt, [0] * len(prompt)
    ans = tok.encode(answer.strip()).ids + [tok.token_to_id(END)]
    return prompt + ans, [0] * len(prompt) + [1] * len(ans)
