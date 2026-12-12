FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
RUN useradd -m appuser
USER appuser
EXPOSE 8000
CMD ["sh", "-c", "python init_db.py && exec gunicorn -b 0.0.0.0:8000 -w 2 app:app"]
