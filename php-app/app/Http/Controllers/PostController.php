<?php

namespace App\Http\Controllers;

use App\Models\Post;
use Illuminate\Contracts\View\View;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\JsonResponse;

class PostController extends Controller
{
    /**
     * The 20 most recently published posts with their authors: two queries.
     */
    private function latest(): Collection
    {
        return Post::query()
            ->with('user')
            ->orderByDesc('published_at')
            ->limit(20)
            ->get();
    }

    public function hello(): JsonResponse
    {
        return response()->json(['message' => 'Hello, World!']);
    }

    public function show(int $id): JsonResponse
    {
        return response()->json(Post::findOrFail($id));
    }

    public function index(): JsonResponse
    {
        return response()->json($this->latest());
    }

    public function vote(int $id): JsonResponse
    {
        $post = Post::findOrFail($id);

        $post->increment('votes');

        return response()->json(['id' => $post->id, 'votes' => $post->votes]);
    }

    public function page(): View
    {
        return view('posts.index', ['posts' => $this->latest()]);
    }
}
