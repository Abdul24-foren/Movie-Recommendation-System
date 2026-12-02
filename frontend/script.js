(() => {
  "use strict";
  const API_BASE = "https://movie-recommendation-backend-msrs.onrender.com";
  const $ = (selector) => document.querySelector(selector);
  const grid = $("#movie-grid"), topGrid = $("#top-grid"), genreList = $("#genre-list");
  const dialog = $("#movie-dialog");
  let allMovies = [], activeGenre = null, toastTimer;

  async function api(path) {
    const response = await fetch(`${API_BASE}${path}`, { headers: { Accept: "application/json" } });
    let body;
    try { body = await response.json(); } catch { throw new Error("The server returned an unreadable response."); }
    if (!response.ok) throw new Error(body.error || body.message || `Request failed (${response.status})`);
    return body;
  }
  function escapeHTML(value) {
    return String(value ?? "").replace(/[&<>"']/g, (char) => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[char]));
  }
  function posterFallback(title) {
    const safe = escapeHTML(title).replace(/"/g, "&quot;");
    return `https://placehold.co/500x750/171c27/e6b96b?text=${encodeURIComponent(safe)}`;
  }
  function posterHTML(movie, className = "") {
    const url = escapeHTML(movie.poster_url || posterFallback(movie.title));
    return `<img class="${className}" src="${url}" alt="${escapeHTML(movie.title)} poster" loading="lazy" onerror="this.onerror=null;this.src='https://placehold.co/500x750/171c27/e6b96b?text=Poster+unavailable'">`;
  }
  function showToast(message) {
    const toast = $("#toast"); toast.textContent = message; toast.classList.add("show");
    clearTimeout(toastTimer); toastTimer = setTimeout(() => toast.classList.remove("show"), 2600);
  }
  function renderMovies(movies, heading = "Explore all movies") {
    $("#results-title").textContent = heading;
    $("#result-count").textContent = `${movies.length} ${movies.length === 1 ? "movie" : "movies"}`;
    if (!movies.length) {
      grid.innerHTML = '<div class="empty-state">No movies found. Try another title or genre.</div>'; return;
    }
    grid.innerHTML = movies.map(movie => `
      <article class="movie-card" data-id="${movie.id}" tabindex="0" role="button" aria-label="View ${escapeHTML(movie.title)} details">
        <div class="movie-poster">${posterHTML(movie)}<span class="rating">★ ${Number(movie.rating).toFixed(1)}</span></div>
        <div class="movie-info"><h3 class="movie-title">${escapeHTML(movie.title)}</h3>
          <div class="movie-meta"><span>${movie.release_year}</span><span class="movie-genres">${escapeHTML((movie.genre || []).slice(0,2).join(" · "))}</span></div></div>
      </article>`).join("");
    grid.querySelectorAll(".movie-card").forEach(card => {
      const open = () => showMovie(Number(card.dataset.id));
      card.addEventListener("click", open);
      card.addEventListener("keydown", e => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); open(); } });
    });
  }
  function renderTop(movies) {
    topGrid.innerHTML = movies.slice(0,5).map((movie,index) => `
      <article class="top-pick" data-id="${movie.id}" tabindex="0" role="button">
        <span class="top-rank">0${index+1}</span>${posterHTML(movie)}
        <div class="top-pick-info"><b>${escapeHTML(movie.title)}</b><span>★ ${Number(movie.rating).toFixed(1)} / 10</span></div>
      </article>`).join("");
    topGrid.querySelectorAll(".top-pick").forEach(card => {
      const open=()=>showMovie(Number(card.dataset.id)); card.addEventListener("click",open);
      card.addEventListener("keydown",e=>{if(e.key==="Enter")open();});
    });
  }
  async function showMovie(id) {
    try {
      const movie = await api(`/movie/${id}`);
      $("#dialog-content").innerHTML = `<div class="dialog-layout">${posterHTML(movie)}
        <div><p class="eyebrow">MOVIE DETAILS</p><h2>${escapeHTML(movie.title)}</h2>
        <div class="dialog-rating">★ ${Number(movie.rating).toFixed(1)} / 10</div>
        <p>${escapeHTML(movie.description)}</p><p><b>Year:</b> ${movie.release_year}<br><b>Genre:</b> ${escapeHTML(movie.genre.join(", "))}</p></div></div>`;
      if (typeof dialog.showModal === "function") dialog.showModal();
    } catch (error) { showToast(error.message); }
  }
  async function loadGenres() {
    const result = await api("/genres");
    genreList.innerHTML = result.genres.map(genre => `<button class="genre-chip" data-genre="${escapeHTML(genre)}">${escapeHTML(genre)}</button>`).join("");
    genreList.querySelectorAll(".genre-chip").forEach(button => button.addEventListener("click", () => filterGenre(button.dataset.genre)));
  }
  async function filterGenre(genre) {
    try {
      activeGenre = genre;
      genreList.querySelectorAll(".genre-chip").forEach(button => button.classList.toggle("active", button.dataset.genre === genre));
      const result = await api(`/recommend/${encodeURIComponent(genre)}`);
      renderMovies(result.movies, `${genre} movies`);
      $("#results-eyebrow").textContent = "GENRE COLLECTION";
      $("#discover").scrollIntoView({behavior:"smooth",block:"start"});
    } catch (error) { showToast(error.message); }
  }
  async function searchMovies(query) {
    try {
      activeGenre = null;
      genreList.querySelectorAll(".genre-chip").forEach(button => button.classList.remove("active"));
      if (!query.trim()) { renderMovies(allMovies); $("#results-eyebrow").textContent="HANDPICKED FOR YOU"; return; }
      const result = await api(`/search?q=${encodeURIComponent(query.trim())}`);
      renderMovies(result.movies, `Search: “${query.trim()}”`);
      $("#results-eyebrow").textContent = "SEARCH RESULTS";
    } catch (error) { showToast(error.message); }
  }
  async function init() {
    try {
      const [movieResult, topResult] = await Promise.all([api("/movies"), api("/top-rated?limit=5")]);
      allMovies = movieResult.movies;
      $("#movie-count").textContent = `${movieResult.count} movies to discover`;
      renderMovies(allMovies); renderTop(topResult.movies); await loadGenres();
    } catch (error) {
      grid.innerHTML = `<div class="empty-state">We couldn't load the movie collection.<br>${escapeHTML(error.message)}<br><br>Check that the Flask API is running, then refresh.</div>`;
      $("#movie-count").textContent = "Collection unavailable";
      showToast("Could not connect to the movie API.");
    }
  }
  $("#search-form").addEventListener("submit", event => { event.preventDefault(); searchMovies($("#search-input").value); });
  $("#search-input").addEventListener("input", event => { if (!event.target.value.trim()) searchMovies(""); });
  $("#clear-filter").addEventListener("click", () => {
    activeGenre = null; genreList.querySelectorAll(".genre-chip").forEach(b=>b.classList.remove("active"));
    $("#search-input").value = ""; renderMovies(allMovies); $("#results-eyebrow").textContent="HANDPICKED FOR YOU";
  });
  $("#dialog-close").addEventListener("click", () => dialog.close());
  dialog.addEventListener("click", event => { if (event.target === dialog) dialog.close(); });
  init();
})();
