import requests
import json
from datetime import datetime

# API URL
url = "https://clinicaltrials.gov/api/v2/studies"
page_size = 500  # max per request
next_page_token = None
all_filtered_studies = []


while True:
    params = {"pageSize": page_size}
    if next_page_token:
        params["pageToken"] = next_page_token

    resp = requests.get(url, params=params)
    data = resp.json()

    for study in data.get("studies", []):

        protocol = study.get("protocolSection", {})
        design_module = protocol.get("designModule", {})
        phases = design_module.get("phases", [])

        if "PHASE3" in phases or "PHASE2" in phases:
            status_module = protocol.get("statusModule", {})
            date_str = status_module.get("studyFirstSubmitDate")
            all_filtered_studies.append(study)
            if date_str:
                try:
                    study_date = datetime.strptime(date_str, "%Y-%m-%d")
                    if study_date >= datetime(2015,1,1) :
                        all_filtered_studies.append(study)
                except ValueError:
                    # skip invalid date formats
                    continue


    next_page_token = data.get("nextPageToken")
    if not next_page_token:
        break

# Save filtered studies into JSON file
with open("phase3_studies_after_2024_all_pages.json", "w", encoding="utf-8") as f:
    json.dump(all_filtered_studies, f, indent=2, ensure_ascii=False)

print(f"Saved {len(all_filtered_studies)} Phase 3 and Phase 2 studies (submitted after 2015-01-01) into phase3_studies_after_2024_all_pages.json")
