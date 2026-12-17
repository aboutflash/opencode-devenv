FROM node:24-trixie-slim

ARG RTK_VERSION=1.4.0
ARG TARGETARCH

RUN apt-get update && apt-get install -y --no-install-recommends \
      git openssh-server openssh-client ca-certificates curl \
      python3 python3-venv python3-pip \
      postgresql-client \
      build-essential gettext-base util-linux \
      mc \
    && rm -rf /var/lib/apt/lists/*

# uv (gepinnt)
COPY --from=ghcr.io/astral-sh/uv:0.13.16 /uv /usr/local/bin/uv

# RTK (Apache-2.0)
RUN case "$TARGETARCH" in \
      amd64) T=x86_64-unknown-linux-musl ;; \
      arm64) T=aarch64-unknown-linux-gnu ;; \
    esac \
 && curl -fsSL "https://github.com/rtk-ai/rtk/releases/download/v${RTK_VERSION}/rtk-${T}.tar.gz" \
    | tar -xz -C /usr/local/bin rtk \
 && chmod 0755 /usr/local/bin/rtk \
 && rtk --version

# codebase-memory-mcp: Installer erst laden, dann ausführen (ohne Config-Eingriff)
RUN curl -fsSL https://raw.githubusercontent.com/DeusData/codebase-memory-mcp/main/install.sh \
      -o /tmp/cbm-install.sh \
 && bash /tmp/cbm-install.sh --dir=/usr/local/bin --skip-config \
 && rm -f /tmp/cbm-install.sh \
 && codebase-memory-mcp --version

# OpenCode global. Das echte Binary wird nach opencode-bin verschoben und
# durch einen Wrapper ersetzt, der immer als Nutzer node startet.
RUN npm config set allow-scripts=@opencode/cli --location=user
RUN npm install -g @opencode/cli \
 && npm cache clean --force \
 && test -e /usr/local/bin/opencode \
 && mv /usr/local/bin/opencode /usr/local/bin/opencode-bin
COPY opencode-wrapper /usr/local/bin/opencode
RUN chmod 0755 /usr/local/bin/opencode

# sshd: nur Key-Login. Host-Keys werden beim Start pro Container erzeugt.
RUN mkdir -p /run/sshd \
 && sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config \
 && sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config \
 && echo "AllowUsers node" >> /etc/ssh/sshd_config \
 && rm -f /etc/ssh/ssh_host_*

COPY init.sh /usr/local/bin/devenv-init
COPY devenv-onboard /usr/local/bin/devenv-onboard
COPY opencode.json.tmpl /etc/devenv/opencode.json.tmpl
COPY opencode.system.json.tmpl /etc/devenv/opencode.system.json.tmpl
RUN chmod 0755 /usr/local/bin/devenv-init /usr/local/bin/devenv-onboard \
 && install -d -o node -g node /home/node/IdeaProjects

WORKDIR /home/node/IdeaProjects
ENTRYPOINT ["/usr/local/bin/devenv-init"]
CMD ["sleep", "infinity"]
