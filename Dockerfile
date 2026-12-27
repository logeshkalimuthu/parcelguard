FROM python:3.14-alpine
ARG VERSION=dev
ENV RELEASE=$VERSION HOST=0.0.0.0 PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
RUN apk upgrade --no-cache && python -m pip install --no-cache-dir --disable-pip-version-check -r requirements.txt && python -m pip check
COPY app.py pricing.py lab.py verify.py load_test.py ./
COPY web/ web/
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["python", "app.py"]
