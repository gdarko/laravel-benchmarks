@extends('layouts.app')

@section('title', 'Latest posts')

@section('content')
    <h1>Latest posts</h1>
    @foreach ($posts as $post)
        <article id="post-{{ $post->id }}">
            <h2>{{ $post->title }}</h2>
            <p class="meta">By {{ $post->user->name }} &middot; {{ $post->votes }} votes</p>
            <p>{{ $post->body }}</p>
        </article>
    @endforeach
@endsection
