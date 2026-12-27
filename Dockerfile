FROM python:3.14-alpine
ARG VERSION=dev
ENV RELEASE=$VERSION HOST=0.0.0.0 PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
# The runtime needs no package installer or its bundled build dependencies.
RUN apk upgrade --no-cache \
    && python -m pip install --no-cache-dir --disable-pip-version-check -r requirements.txt \
    && python -m pip check \
    && python -m pip uninstall --yes pip \
    && rm -rf /usr/local/lib/python3.14/ensurepip
COPY app.py pricing.py lab.py verify.py load_test.py ./
COPY web/ web/
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["python", "app.py"]
