# ProjectBot: a tiny chat model trained from scratch

ProjectBot is a small GPT-style language model with about 3.75M parameters. It was trained
from scratch with no pretrained weights. It answers questions about the
[Mega Project List](../README.md) in this repository, and it runs on an ordinary CPU.

```
you> what is the fibonacci sequence project?
bot> Fibonacci Sequence (Numbers): Enter a number and have the program generate the Fibonacci sequence to that number or to the Nth number.
you> Which section has Caesar cipher?
bot> Caesar cipher is in the Security category.
```

## How it works

| Part | File | What it does |
|---|---|---|
| Data | `projectbot/data.py` | Parses `../README.md` into 92 projects in 13 categories, then generates question/answer pairs from phrasing templates. Some of the training questions are lower-cased or have a typo. |
| Tokenizer | `projectbot/tokenizer.py` | A byte-level BPE tokenizer with a 2,048-token vocabulary, trained on our own corpus. It adds the chat tokens `<\|user\|>`, `<\|bot\|>` and `<\|end\|>`. |
| Model | `projectbot/model.py` | A decoder-only transformer written from scratch: 4 layers, 4 heads, 256-dim embeddings, 256-token context, tied embeddings. |
| Training | `projectbot/train.py` | AdamW with warmup and a cosine schedule. The loss counts only the answer tokens. Weights are saved as fp16. |
| Evaluation | `projectbot/evaluate.py` | Scores answers to **held-out phrasings** that never appear in training. |
| Chat | `projectbot/chat.py` | An interactive command-line chat, or a one-shot answer to a question. |

## Usage

```bash
pip install -r requirements.txt          # CPU PyTorch is enough
python -m projectbot.chat                # interactive chat (uses checkpoints/)
python -m projectbot.chat "List the Graph projects."
python -m projectbot.evaluate            # held-out accuracy
python -m projectbot.train --steps 3000  # retrain (~35 min on 4 CPU cores)
python -m pytest -q                      # unit tests
```

To teach it something else, edit the templates or the data source in `projectbot/data.py`
and retrain.

## Results

RESULTS_PLACEHOLDER

## Limitations

- It only knows the project list. A model this small, trained on this little data, has no
  general knowledge. For other questions it is trained to say it doesn't know, but it can
  still produce confident nonsense for unusual inputs.
- It handles one turn at a time. It does not remember earlier messages in the chat.
- It mostly recalls answers it learned. It generalizes to new phrasings and small typos,
  not to new facts.
