# 🎓 EduVerify – Blockchain Exam Integrity System

EduVerify is a smart contract built with **Clarity** on the **Stacks blockchain**.  
It ensures **fairness, transparency, and immutability** in academic examinations by recording exams, questions, answers, and results on-chain.

---

 Features

- **Admin Controls**  
  - Assign and revoke examiner roles.
  - Manage exam lifecycle.

- **Exam Management**  
  - Create exams with title, start block, and end block.
  - Prevents exams outside valid time windows.

- **Question Registry**  
  - Examiners add hashed questions to preserve confidentiality.

- **Student Submissions**  
  - Students submit hashed answers only during valid exam windows.
  - Each student can submit once per exam.

- **Result Recording**  
  - Examiners record student results after submission.
  - Immutable record stored on-chain.

- **Verification Tools**  
  - Public queries for:
    - Exam details  
    - Submissions  
    - Recorded results  

---

Contract Architecture

Roles
- **Admin** → Manages examiners.  
- **Examiner** → Creates exams, adds questions, records results.  
- **Student** → Submits hashed answers.  

 Data Maps
- `exams` → Stores exam metadata (title, start, end).  
- `questions` → Stores hashed exam questions.  
- `submissions` → Records student answer hashes.  
- `results` → Stores final scores.  

Error Codes
| Code | Meaning |
|------|----------|
| `u100` | Unauthorized |
| `u101` | Not an examiner |
| `u102` | Exam not found |
| `u103` | Invalid exam window |
| `u104` | Already submitted |
| `u105` | Result already recorded |

Deployment (with Clarinet)

1. Install [Clarinet](https://github.com/hirosystems/clarinet).
2. Clone this repo:
   ```bash
   git clone https://github.com/your-username/eduverify.git
   cd eduverify
