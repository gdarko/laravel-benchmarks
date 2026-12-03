package routes

import (
	laravel "go.laravel.com"
	"go.laravel.com/config"
	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/handlers/posts"
)

func API(route *routing.Router, cfg *config.Config) {
	route.Get("/version", version)

	route.Get("/hello", posts.Hello)
	route.Get("/posts", posts.Index)
	route.Get("/posts/{id}", posts.Show)
	route.Post("/posts/{id}/vote", posts.Vote)
}

func version(*web.Request) *web.Response {
	return web.JSON(map[string]string{"laravel": laravel.Version})
}
