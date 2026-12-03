<!DOCTYPE html>
<html lang="en">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>@yield('title') - Bench</title>
    </head>
    <body>
        <header>
            <nav><a href="/posts">Posts</a></nav>
        </header>
        <main>
            @yield('content')
        </main>
        <footer>Benchmark fixture</footer>
    </body>
</html>
