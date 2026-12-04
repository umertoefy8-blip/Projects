import torch

from projectbot.data import build_examples, categories, parse_projects
from projectbot.model import GPT, GPTConfig
from projectbot.tokenizer import END, encode_example, train_tokenizer
from projectbot.train import make_batch


def test_parse_projects():
    ps = parse_projects()
    assert len(ps) >= 90
    assert "Numbers" in categories(ps) and "Security" in categories(ps)
    gif = next(p for p in ps if p.title == "GIF Creator")  # line without " - " separator
    assert gif.description.startswith("A program that puts together")
    assert all(p.description for p in ps)


def test_eval_phrasings_unseen_in_train():
    ps = parse_projects()
    train_q = {q for q, _ in build_examples(ps, "train")}
    held_q = {q for q, _ in build_examples(ps, "eval")}
    assert not train_q & held_q


def test_tokenizer_roundtrip_and_mask():
    tok = train_tokenizer(["What is Fibonacci Sequence? Fibonacci (Numbers): generate it."], 300)
    ids, mask = encode_example(tok, "What is X?", "An answer.")
    assert ids[-1] == tok.token_to_id(END)
    assert len(ids) == len(mask) and mask[0] == 0 and mask[-1] == 1
    ans_ids = [i for i, m in zip(ids, mask) if m][:-1]
    assert tok.decode(ans_ids) == "An answer."


def test_model_forward_and_overfit():
    torch.manual_seed(0)
    tok = train_tokenizer(["hi there", "hello friend"], 300)
    enc = [encode_example(tok, "hi", "hello friend")] * 4
    x, y, m = make_batch(enc, 0, range(4))
    model = GPT(GPTConfig(vocab_size=tok.get_vocab_size(), block_size=32, n_layer=1, n_head=2,
                          n_embd=32, dropout=0.0))
    logits, loss0 = model(x, y, m)
    assert logits.shape == (4, x.shape[1], tok.get_vocab_size())
    opt = torch.optim.AdamW(model.parameters(), lr=1e-2)
    for _ in range(60):
        _, loss = model(x, y, m)
        opt.zero_grad(); loss.backward(); opt.step()
    assert loss.item() < 0.1 < loss0.item()
    prompt, _ = encode_example(tok, "hi")
    out = model.eval().generate(torch.tensor([prompt]), 10, stop_id=tok.token_to_id(END))
    gen = [t for t in out[0, len(prompt):].tolist() if t != tok.token_to_id(END)]
    assert tok.decode(gen) == "hello friend"
