# net-sandbox-test

Reproducible Linux networking **builds** and **drills** running inside **GitHub Codespaces**.

Instead of saving live virtual network state, every topology is stored as a script or config blueprint in this repo. Opening a Codespace provisions the tools via `.devcontainer/`, and running any build script reconstructs the topology directly in the Linux kernel.

---

## Repository Structure

```text
net-sandbox-test/
├── .devcontainer/
│   ├── devcontainer.json   # Codespace privileges (--privileged, NET_ADMIN)
│   └── Dockerfile          # Base Ubuntu image + networking tools
├── builds/                 # Reproducible topology blueprints
├── drills/                 # Fault-injection & break/fix exercises
└── README.md
