FROM python:3.13-alpine
RUN apk add --no-cache tzdata \
 && adduser -D -u 10001 app \
 && mkdir /data && chown app /data
WORKDIR /app
COPY server.py .
USER app
ENV PYTHONUNBUFFERED=1
VOLUME /data
EXPOSE 8787
HEALTHCHECK --interval=60s --timeout=5s CMD wget -qO- http://127.0.0.1:8787/health || exit 1
CMD ["python", "server.py"]
