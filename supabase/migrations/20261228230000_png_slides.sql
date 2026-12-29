-- Slides can be PNG files too. All pictures keep the path ending .svg, because rows and access rules only know the
-- hash; the stored content type and the content itself tell the format.
update storage.buckets set allowed_mime_types = array['image/svg+xml', 'image/png'] where id = 'slides';
