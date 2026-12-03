package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createPostsTable(ctx context.Context) error {
	return schema.Create(ctx, "posts", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("user_id").Constrained().CascadeOnDelete()
		table.String("title")
		table.Text("body")
		table.BigInteger("votes").Default(0)
		table.Timestamp("published_at").Nullable()
		table.Timestamps()

		table.Index("published_at")
	})
}
