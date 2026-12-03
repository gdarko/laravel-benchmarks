use laravel::prelude::*;
use serde_json::json;

use crate::http::handlers::posts;

pub fn routes(route: &mut Router) {
    route.get("/version", async || Json(json!({ "laravel": laravel::VERSION })));

    route.get("/hello", posts::hello);
    route.get("/posts", posts::index);
    route.get("/posts/{id}", posts::show);
    route.post("/posts/{id}/vote", posts::vote);

    route.fallback(async || laravel::abort(404));
}
