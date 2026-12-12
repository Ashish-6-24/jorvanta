.PHONY: help up down logs test

help:
	@echo "Jorvanta local application targets"
	@echo "  make up         Start the app, MySQL, Ollama, and configured model"
	@echo "  make down       Stop local stack"
	@echo "  make logs       Tail local container logs"
	@echo "  make test       Run backend Maven tests"

up:
	docker compose up -d --build

down:
	docker compose down

logs:
	docker compose logs -f

test:
	cd backend && ./mvnw -B clean verify
