FROM registry.access.redhat.com/ubi9/nodejs-20-minimal@sha256:87f2eb0ce06e922a7629fa94fad62ed4e6be05931852b779269e0692282a099e
WORKDIR /opt/app-root/src
COPY package.json server.js ./
ARG GIT_SHA
LABEL org.opencontainers.image.revision=$GIT_SHA
EXPOSE 8080
USER 1001
CMD ["node", "server.js"]
