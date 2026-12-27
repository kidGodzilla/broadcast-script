# Dokku deploy wrapper for Broadcast (sendbroadcast.net).
#
# This adds NOTHING to the app. It only re-tags Broadcast's prebuilt private image
# so Dokku can run it with the Procfile in this repo (web + worker) instead of the
# image's default entrypoint (its built-in Thruster TLS server on 80/443, which
# would collide with Dokku terminating TLS in front).
#
# The real app source lives in the image and is pulled at build time via FROM.
# Nothing secret is baked in — registry auth happens on the host (see DOKKU.md).
#
# Upgrade by bumping the tag below and redeploying (see DOKKU.md). The tag is
# pinned, not "latest", so a rebuild can never move the app to a release nobody
# chose — releases carry database migrations, and those do not roll back.
# Override per-host (e.g. for the arm64 image) with:
#   dokku docker-options:add broadcast build \
#     '--build-arg BROADCAST_IMAGE=gitea.hostedapp.org/broadcast/broadcast-arm:2.35.0'
ARG BROADCAST_IMAGE=gitea.hostedapp.org/broadcast/broadcast:3.20.2

# Debian 13 ships Mozilla's April 2025 root list. Take Ubuntu 24.04's current
# one instead, so outbound TLS (SMTP, webhooks) trusts newer roots (t3418).
FROM ubuntu:24.04 AS cacerts
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*

FROM ${BROADCAST_IMAGE}
USER root
RUN rm -rf /usr/share/ca-certificates/mozilla
COPY --from=cacerts /usr/share/ca-certificates/mozilla/ /usr/share/ca-certificates/mozilla/
COPY --from=cacerts /etc/ca-certificates.conf /etc/ca-certificates.conf
RUN update-ca-certificates --fresh \
 && test -e /etc/ssl/certs/SECOM_TLS_RSA_Root_CA_2024.pem
# Mailgun webhooks carry the receipt id in user-variables, not headers (t10186).
COPY patches/mailgun_webhook_user_variables.rb /tmp/
RUN ruby /tmp/mailgun_webhook_user_variables.rb /rails/app/models/concerns/mailgun_webhook.rb \
 && rm /tmp/mailgun_webhook_user_variables.rb
USER 1000:1000
