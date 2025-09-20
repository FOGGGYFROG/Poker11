# Poker Bot - Environment Locking

- Use `requirements.lock.txt` to reproduce the exact environment:

```bash
pip install -r requirements.lock.txt
```

- To generate/update the lock file locally:

```bash
bash tools/generate_lock.sh
```

- CUDA/cuDNN/PyTorch notes:
  - Match PyTorch and CUDA toolkit versions to your driver/cluster.
  - Example (CUDA 12.1):

```bash
pip install torch==2.3.1 --index-url https://download.pytorch.org/whl/cu121
```

Then re-run `tools/generate_lock.sh` to freeze the final set.

