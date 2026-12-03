package posts

import (
	"context"

	"go.laravel.com/model"
	"go.laravel.com/web"

	"app/models"
)

// latest returns the 20 most recently published posts with their authors: two queries.
func latest(ctx context.Context) ([]models.Post, error) {
	return model.Query[models.Post]().
		With("user").
		OrderByDesc("published_at").
		Limit(20).
		Get(ctx)
}

func Hello(*web.Request) *web.Response {
	return web.JSON(map[string]string{"message": "Hello, World!"})
}

func Show(r *web.Request) *web.Response {
	id, err := r.PathInt("id")
	if err != nil {
		return web.Fail(err)
	}

	post, err := model.Find[models.Post](r, id)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(post)
}

func Index(r *web.Request) *web.Response {
	posts, err := latest(r)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(posts)
}

func Vote(r *web.Request) *web.Response {
	id, err := r.PathInt("id")
	if err != nil {
		return web.Fail(err)
	}

	post, err := model.Find[models.Post](r, id)
	if err != nil {
		return web.Fail(err)
	}

	if err := model.Increment(r, &post, "votes", 1); err != nil {
		return web.Fail(err)
	}

	return web.JSON(map[string]int64{"id": post.ID, "votes": post.Votes})
}

type PageData struct {
	Posts []models.Post
}

func Page(r *web.Request) *web.Response {
	posts, err := latest(r)
	if err != nil {
		return web.Fail(err)
	}

	return web.View("posts.index", PageData{Posts: posts})
}
