module school_mang_system::students {

    use std::string;
    use std::vector;
    use sui::object::{UID};
    use sui::tx_context::{TxContext, new_tx_context};
    use std::signer;

    public struct CourseRecord has store, drop {
        pub code: string::String,
        pub score: u64,
        pub unit: u64,
        pub grade: string::String,
        pub grade_point: u64,
    }

    public struct Student has key, store {
        pub id: UID,
        pub owner: address,
        pub name: string::String,
        pub courses: vector<CourseRecord>,

        // academic tracking
        pub current_gpa: u64,       // GPA of the latest released semester (scaled as integer)
        pub cgpa: u64,              // Cumulative GPA (scaled as integer)
        pub completed_units: u64    // total units completed so far
    }

    public fun new_student(id: UID, owner: address, name: string::String): Student {
        Student {
            id,
            owner,
            name,
            courses: vector::empty<CourseRecord>(),
            current_gpa: 0,
            cgpa: 0,
            completed_units: 0
        }
    }

    /// Add a course record (initially score 0) to a student
    public fun add_course(student: &mut Student, code: string::String, unit: u64) {
        let rec = CourseRecord {
            code,
            score: 0,
            unit,
            grade: string::utf8(b""),
            grade_point: 0
        };
        vector::push_back(&mut student.courses, rec);
    }

    /// Internal helper: calculate grade string and grade point
    public fun calculate_grade(score: u64): (string::String, u64) {
        if (score >= 70) {
            (string::utf8(b"A"), 5)
        } else if (score >= 60) {
            (string::utf8(b"B"), 4)
        } else if (score >= 50) {
            (string::utf8(b"C"), 3)
        } else if (score >= 45) {
            (string::utf8(b"D"), 2)
        } else {
            (string::utf8(b"F"), 0)
        }
    }

    public fun set_score(student: &mut Student, course_code: &string::String, score: u64) {
        let len = vector::length(&student.courses);
        let mut i = 0;
        while (i < len) {
            let cr_ref = &mut vector::borrow_mut(&mut student.courses, i);
            if (string::equal(&cr_ref.code, course_code)) {
                let (grade, gp) = calculate_grade(score);
                cr_ref.score = score;
                cr_ref.grade = grade;
                cr_ref.grade_point = gp;
                return;
            };
            i = i + 1;
        };
        // If course not found, function simply returns (caller should ensure course exists)
    }

    public fun compute_points_and_units(student: &Student): (u128, u128) {
        let total_points: u128 = 0;
        let total_units: u128 = 0;
        let len = vector::length(&student.courses);
        let mut i = 0;
        let mut tp = total_points;
        let mut tu = total_units;
        while (i < len) {
            let cr = &vector::borrow(&student.courses, i);
            // grade_point * unit
            tp = tp + (u128::from(cr.grade_point) * u128::from(cr.unit));
            tu = tu + u128::from(cr.unit);
            i = i + 1;
        };
        (tp, tu)
    }
}