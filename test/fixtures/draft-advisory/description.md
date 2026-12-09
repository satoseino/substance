### Summary

The proxy joins a user-supplied path onto the provider URL without normalizing it.

### Details

### Root cause

1. **The path is not normalized.** See `proxy.py`.

### Proof of concept

### Steps

1. `curl "$REGISTRY/proxy/../admin"` returns 200.

### Impact

**Type:** CWE-22.
