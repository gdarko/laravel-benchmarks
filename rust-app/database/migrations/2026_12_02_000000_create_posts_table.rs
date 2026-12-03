use laravel::db::AnyTransaction;

pub async fn migrate(tx: &mut AnyTransaction<'_>) -> laravel::Result<()> {
    tx.schema()
        .create("posts", |table| {
            table.id();
            table.foreign_id("user_id").constrained().cascade_on_delete();
            table.string("title");
            table.text("body");
            table.big_integer("votes").default(0);
            table.timestamp("published_at").nullable();
            table.timestamps();

            table.index(["published_at"]);
        })
        .await
}
