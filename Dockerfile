ARG AGENT=codex

FROM node:22-bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    git \
    ripgrep \
    python3 \
    python3-pip \
    build-essential \
    curl \
  && rm -rf /var/lib/apt/lists/*

# Install agent CLI based on AGENT build argument
ARG AGENT
RUN if [ "$AGENT" = "codex" ]; then \
      npm install -g @openai/codex; \
    elif [ "$AGENT" = "claude" ]; then \
      curl -fsSL https://claude.ai/install.sh | bash; \
    else \
      echo "Unknown agent: $AGENT. Supported: codex, claude" && exit 1; \
    fi

WORKDIR /work

CMD ["bash"]
