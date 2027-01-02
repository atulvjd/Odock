# Odock widget SDK

Any external program can publish a local JSON widget. The included Python producer uses only the standard library. Run it from this directory and choose a new file dedicated to your feed. Each publish replaces that file.

```python
from odock_widget import publish
publish("~/Desktop/build-status.json", "Build", "8 of 10 checks", progress=0.8,
        link="https://github.com/atulvjd/Odock/actions")
```

In **Tools → Integrations**, select the JSON file. Preview it there without changing any docks. To show it on a dock, add **Custom JSON widget** in Studio. The reader checks the selected file every 30 seconds while active, or every two minutes in low-power mode.

A feed is one regular local file up to 64 KiB with version 1, a title up to 64 characters, and a value up to 512 characters. Optional progress ranges from 0 to 1. Optional links must be HTTPS without credentials. Links open only when clicked. Replace the file atomically so readers see complete updates.

Odock supports one shared feed. Publishers run separately under your control. Odock does not execute scripts or load foreign binaries from feeds.
