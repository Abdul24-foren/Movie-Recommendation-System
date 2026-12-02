import json
import logging
import os
from pathlib import Path
from flask import Flask, jsonify, request
from flask_cors import CORS
from werkzeug.exceptions import HTTPException

BASE_DIR = Path(__file__).resolve().parent
DATA_FILE = Path(os.getenv("MOVIES_DATA_FILE", BASE_DIR / "movies.json"))
logging.basicConfig(level=os.getenv("LOG_LEVEL", "INFO"))
logger = logging.getLogger(__name__)

def load_movies():
    try:
        with DATA_FILE.open("r", encoding="utf-8") as file:
            movies = json.load(file)
        if not isinstance(movies, list):
            raise ValueError("Movie dataset must be a JSON array")
        return movies
    except (OSError, json.JSONDecodeError, ValueError) as exc:
        logger.exception("Unable to load movie dataset")
        raise RuntimeError("Movie dataset is unavailable or invalid") from exc

def create_app():
    app = Flask(__name__)
    CORS(app, resources={r"/*": {"origins": os.getenv("CORS_ORIGINS", "*")}})
    app.config["JSON_SORT_KEYS"] = False

    @app.get("/")
    def status():
        return jsonify({"status": "ok", "service": "movie-recommendation-api", "version": "1.0.0"})

    @app.get("/health")
    def health():
        try:
            count = len(load_movies())
            return jsonify({"status": "healthy", "movie_count": count}), 200
        except RuntimeError:
            return jsonify({"status": "unhealthy", "error": "Dataset unavailable"}), 503

    @app.get("/movies")
    def all_movies():
        movies = load_movies()
        return jsonify({"count": len(movies), "movies": movies})

    @app.get("/movie/<int:movie_id>")
    def movie_detail(movie_id):
        movie = next((m for m in load_movies() if m.get("id") == movie_id), None)
        if movie is None:
            return jsonify({"error": "Movie not found", "movie_id": movie_id}), 404
        return jsonify(movie)

    @app.get("/recommend/<genre>")
    def recommend(genre):
        requested = genre.strip().casefold()
        if not requested:
            return jsonify({"error": "Genre is required"}), 400
        movies = load_movies()
        genres = {g.casefold() for m in movies for g in m.get("genre", [])}
        if requested not in genres:
            return jsonify({"error": "Invalid genre", "available_genres": sorted(genres)}), 404
        matches = [m for m in movies if requested in [g.casefold() for g in m.get("genre", [])]]
        return jsonify({"genre": genre, "count": len(matches), "movies": matches})

    @app.get("/search")
    def search():
        query = request.args.get("q", "").strip()
        if not query:
            return jsonify({"error": "Query parameter 'q' is required"}), 400
        matches = [m for m in load_movies() if query.casefold() in m.get("title", "").casefold()]
        return jsonify({"query": query, "count": len(matches), "movies": matches})

    @app.get("/genres")
    def genres():
        values = sorted({g for movie in load_movies() for g in movie.get("genre", [])}, key=str.casefold)
        return jsonify({"count": len(values), "genres": values})

    @app.get("/top-rated")
    def top_rated():
        movies = sorted(load_movies(), key=lambda m: float(m.get("rating", 0)), reverse=True)
        limit = request.args.get("limit", default=10, type=int)
        if limit is None or limit < 1 or limit > 100:
            return jsonify({"error": "limit must be an integer between 1 and 100"}), 400
        return jsonify({"count": min(limit, len(movies)), "movies": movies[:limit]})

    @app.errorhandler(HTTPException)
    def handle_http_error(error):
        return jsonify({"error": error.name, "message": error.description}), error.code

    @app.errorhandler(Exception)
    def handle_unexpected_error(error):
        logger.exception("Unhandled application error")
        return jsonify({"error": "Internal server error"}), 500

    return app

app = create_app()

if __name__ == "__main__":
    # Development only. Production container runs Gunicorn.
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")), debug=False)
