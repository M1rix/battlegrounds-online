FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY adapter.py schema.sql learned.py trainer_rules.py training.py city_training.py inventory.py inventory_rules.py ./
USER 65534:65534
ENV PYTHONUNBUFFERED=1
CMD ["python", "adapter.py"]
