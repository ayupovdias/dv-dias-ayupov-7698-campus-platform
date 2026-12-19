FROM postgres:18.7-alpine
RUN apk add --no-cache aws-cli bash curl coreutils
COPY backup.sh restore.sh healthcheck.sh /usr/local/bin/
RUN chmod 0755 /usr/local/bin/backup.sh /usr/local/bin/restore.sh /usr/local/bin/healthcheck.sh
USER 70
WORKDIR /tmp
ENTRYPOINT []
CMD ["backup.sh", "--help"]
