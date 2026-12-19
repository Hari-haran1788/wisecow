FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends bash cowsay fortune-mod fortunes-min netcat-openbsd \
    && rm -rf /var/lib/apt/lists/*

ENV PATH="/usr/games:${PATH}"

WORKDIR /app
COPY --chown=10001:10001 wisecow.sh /app/wisecow.sh
RUN chown 10001:10001 /app && chmod 0555 /app/wisecow.sh

USER 10001:10001
EXPOSE 4499

CMD ["/app/wisecow.sh"]
