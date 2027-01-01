-- Slides without a picture, and any number of pictures and videos per slide.

-- Null for a slide that only has a background and elements. Everything else a slide uses is named in its data as
-- "media/<hash>.<ending>" and stored in the bucket like the slide's picture.
alter table public.deck_slides alter column svg_hash drop not null;

-- All files keep the path <deck_id>/<hash>.svg, because the access rules only know that form; the stored content type
-- and the content itself tell the format.
update storage.buckets
set allowed_mime_types = array[
        'image/svg+xml', 'image/png', 'image/jpeg', 'image/gif', 'image/webp', 'video/mp4', 'video/quicktime'
    ],
    file_size_limit = 52428800
where id = 'slides';
