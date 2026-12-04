-- Knowledge base (RAG) table and similarity-search function for the Supabase Vector Store node.
-- In n8n set: Table Name = techzone_documents, Query Name = match_techzone_documents

create extension if not exists vector;

create table techzone_documents (
  id bigserial primary key,
  content text,          -- chunk text
  metadata jsonb,        -- source, version, ...
  embedding vector       -- no fixed dimension: fine for a small demo; in production fix the dimension and add an HNSW index
);

alter table techzone_documents enable row level security;

create or replace function match_techzone_documents (
  query_embedding vector,
  match_count int default null,
  filter jsonb default '{}'
) returns table (
  id bigint,
  content text,
  metadata jsonb,
  similarity float
)
language plpgsql
as $$
#variable_conflict use_column
begin
  return query
  select
    id,
    content,
    metadata,
    1 - (techzone_documents.embedding <=> query_embedding) as similarity
  from techzone_documents
  where metadata @> filter
  order by techzone_documents.embedding <=> query_embedding
  limit match_count;
end;
$$;
