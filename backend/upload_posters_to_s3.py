"""Upload poster images named by movie ID and update movies.json.
Example: python upload_posters_to_s3.py --bucket BUCKET --directory ../poster-assets --region ap-south-1 --cloudfront-domain d123.cloudfront.net
Use an AWS profile, environment credentials, or an IAM role; never pass access keys.
"""
import argparse
import json
import mimetypes
from pathlib import Path
import boto3

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bucket", required=True)
    parser.add_argument("--directory", type=Path, required=True)
    parser.add_argument("--region", default=None)
    parser.add_argument("--cloudfront-domain", default=None)
    args = parser.parse_args()
    dataset = Path(__file__).with_name("movies.json")
    movies = json.loads(dataset.read_text(encoding="utf-8"))
    s3 = boto3.client("s3", region_name=args.region)
    updated = 0
    for movie in movies:
        candidates = sorted(f for f in args.directory.glob(f"{movie['id']}.*") if f.is_file())
        if not candidates:
            continue
        file_path = candidates[0]
        content_type = mimetypes.guess_type(file_path.name)[0] or "application/octet-stream"
        key = f"posters/{file_path.name}"
        s3.upload_file(str(file_path), args.bucket, key, ExtraArgs={"ContentType": content_type})
        region = args.region or s3.meta.region_name
        if args.cloudfront_domain:
            movie["poster_url"] = f"https://{args.cloudfront_domain}/{key}"
        else:
            movie["poster_url"] = f"https://{args.bucket}.s3.{region}.amazonaws.com/{key}"
        updated += 1
    dataset.write_text(json.dumps(movies, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Updated {updated} poster URL(s) in {dataset}. Rebuild and redeploy the backend.")
if __name__ == "__main__":
    main()
