use laravel::model::update;
use laravel::prelude::*;
use laravel::view::View;
use serde_json::{Value, json};

use crate::models::Post;

/// The 20 most recently published posts with their authors: two queries.
async fn latest() -> laravel::Result<Vec<Post>> {
    Post::query()
        .with(Post::user)
        .order_by(Post::published_at.desc())
        .limit(20)
        .get()
        .await
}

pub async fn hello() -> Json<Value> {
    Json(json!({ "message": "Hello, World!" }))
}

pub async fn show(Params(id): Params<i64>) -> laravel::Result<Json<Post>> {
    Ok(Json(Post::find_or_fail(id).await?))
}

pub async fn index() -> laravel::Result<Json<Vec<Post>>> {
    Ok(Json(latest().await?))
}

pub async fn vote(Params(id): Params<i64>) -> laravel::Result<Json<Value>> {
    let mut post = Post::find_or_fail(id).await?;

    update!(post { votes += 1 }).await?;

    Ok(Json(json!({ "id": post.id, "votes": post.votes })))
}

pub async fn page() -> laravel::Result<View> {
    let posts = latest().await?;

    Ok(view("posts.index", data! { posts }))
}
