FROM registry.access.redhat.com/ubi9-minimal:latest

ARG TARGETARCH

ENV USER_NAME="app"
ENV USER_HOME="/workspace"
ENV USER_UID="35000"
ENV USER_GID="35000"
ENV TERRAGRUNT_VERSION="1.2.2"
ENV TOFU_VERSION="1.13.9"
ENV TERRAFORM_VERSION="1.17.2"
ENV SOPS_VERSION="3.13.3"
ENV AGE_VERSION="1.3.2"


RUN --mount=type=cache,target=/var/lib/dnf/,sharing=locked microdnf update --assumeyes && microdnf --assumeyes install git gzip jq nmap-ncat procps-ng tar unzip wget zip \
    && groupadd --gid "${USER_GID}" "${USER_NAME}" && adduser --uid "${USER_UID}" --gid "${USER_GID}" --home "${USER_HOME}" "${USER_NAME}" && mkdir -p /workspace \
    && chown -R "${USER_UID}:${USER_GID}" "${USER_HOME}" && microdnf clean all

RUN install -d -m 0755 /var/log/toolbox \
 && install -m 0622 -o ${USER_NAME} /dev/null /var/log/toolbox/commands.log \
 && cat > /etc/profile.d/zz-cmdlog.sh <<'EOF'
[ -n "$BASH_VERSION" ] && [[ $- == *i* ]] || return 0
HISTCONTROL=                       
HISTTIMEFORMAT='%Y-%m-%dT%H:%M:%S%z '
__log_cmd() {
  local n ts c
  read -r n ts c <<< "$(history 1)"
  [[ -n "$c" && "$n" != "$__last_n" ]] && \
    printf '%s [cmd] %s: %s\n' "$ts" "$(id -un)" "$c" >> /var/log/toolbox/commands.log
  __last_n=$n
}
PROMPT_COMMAND="__log_cmd${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
EOF

WORKDIR /tmp

RUN set -eux; case "${TARGETARCH}" in amd64) AWS_ARCH="x86_64" ;; arm64) AWS_ARCH="aarch64" ;; *) echo "Arch not supported: ${TARGETARCH}" >&2; exit 1 ;; esac; wget -q -O "awscliv2.zip" "https://awscli.amazonaws.com/awscli-exe-linux-${AWS_ARCH}.zip" && unzip -q awscliv2.zip && ./aws/install -i /usr/local/aws-cli -b /usr/local/bin && rm -rf awscliv2.zip ./aws

RUN wget -q -O "terragrunt" "https://github.com/gruntwork-io/terragrunt/releases/download/v${TERRAGRUNT_VERSION}/terragrunt_linux_${TARGETARCH}" \
    && mv "terragrunt" "/usr/local/bin/terragrunt" && chmod +x "/usr/local/bin/terragrunt"

RUN wget -q -O "tofu.tar.gz" "https://github.com/opentofu/opentofu/releases/download/v${TOFU_VERSION}/tofu_${TOFU_VERSION}_linux_${TARGETARCH}.tar.gz" \
    && tar xfz "tofu.tar.gz" && mv "tofu" "/usr/local/bin/tofu" && chmod +x "/usr/local/bin/tofu" && rm -f *

RUN wget -q -O "terraform.zip" "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${TARGETARCH}.zip" \
    && unzip "terraform.zip" && mv "terraform" "/usr/local/bin/terraform" && chmod +x "/usr/local/bin/terraform" && rm -f *

RUN wget -q -O "sops" "https://github.com/getsops/sops/releases/download/v${SOPS_VERSION}/sops-v${SOPS_VERSION}.linux.${TARGETARCH}" \
    && mv "sops" "/usr/local/bin/sops" && chmod +x "/usr/local/bin/sops"

RUN wget -q -O "age.tar.gz" "https://github.com/FiloSottile/age/releases/download/v${AGE_VERSION}/age-v${AGE_VERSION}-linux-${TARGETARCH}.tar.gz" \
    && tar xfz "age.tar.gz" && rm -f "age/LICENSE" && mv age/* "/usr/local/bin" && rm -rf age


USER "${USER_NAME}"
WORKDIR "${USER_HOME}"

RUN mkdir "${USER_HOME}/.aws" && echo -en '[default]\nregion = us-east-1\noutput = json\n' > "${USER_HOME}/.aws/config"

CMD ["tail", "-n", "0", "-F", "/var/log/toolbox/commands.log"]