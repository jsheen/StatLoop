# One image for the gate and the agent; compose picks the command and the networks.
FROM python:3.12-slim
COPY --from=ghcr.io/astral-sh/uv:0.9 /uv /usr/local/bin/uv

ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PROJECT_ENVIRONMENT=/venv PATH=/venv/bin:$PATH
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-install-project --extra agent --group dev
COPY statloop/ statloop/
COPY tests/ tests/
RUN uv sync --frozen --extra agent --group dev \
 && STATLOOP_GATE_AUTOSTART=0 pytest -q

RUN useradd --system --no-create-home statloop
USER statloop
EXPOSE 8080
CMD ["uvicorn", "statloop.gate.app:app", "--host", "0.0.0.0", "--port", "8080"]
