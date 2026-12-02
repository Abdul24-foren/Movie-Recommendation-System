import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app import create_app

def client():
    app = create_app()
    app.config.update(TESTING=True)
    return app.test_client()

def test_status_and_health():
    c = client()
    assert c.get("/").status_code == 200
    assert c.get("/health").get_json()["movie_count"] >= 30

def test_all_movies_and_schema():
    response = client().get("/movies")
    assert response.status_code == 200
    body = response.get_json()
    assert body["count"] >= 30
    required = {"id", "title", "genre", "rating", "release_year", "description", "poster_url"}
    assert required.issubset(body["movies"][0])

def test_movie_found_and_missing():
    c = client()
    assert c.get("/movie/1").status_code == 200
    assert c.get("/movie/99999").status_code == 404

def test_recommend_valid_and_invalid():
    c = client()
    assert c.get("/recommend/Drama").status_code == 200
    assert c.get("/recommend/not-a-genre").status_code == 404

def test_search_valid_empty_and_missing_query():
    c = client()
    assert c.get("/search?q=matrix").get_json()["count"] == 1
    assert c.get("/search?q=not-a-real-movie").get_json()["count"] == 0
    assert c.get("/search").status_code == 400

def test_genres_and_top_rated():
    c = client()
    assert "Drama" in c.get("/genres").get_json()["genres"]
    movies = c.get("/top-rated?limit=5").get_json()["movies"]
    assert len(movies) == 5
    assert movies[0]["rating"] >= movies[-1]["rating"]
    assert c.get("/top-rated?limit=0").status_code == 400
