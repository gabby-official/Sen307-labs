
-- VUA-SEN307 Lab 7: Views, Stored Procedures and Triggers
-- Name: Ogbobe Uchechukwu Marian     Matric: vug_sen_24_11799;


USE sen307_vug_sen_24_11799;
-- PART 1: A View

CREATE OR REPLACE VIEW student_course_summary AS
SELECT s.student_id, s.matric_no, s.full_name,
       COUNT(e.course_id) AS total_courses
FROM Student s
LEFT JOIN Enrolment e ON s.student_id = e.student_id
GROUP BY s.student_id, s.matric_no, s.full_name;


SELECT * FROM student_course_summary ORDER BY total_courses DESC;


SELECT * FROM student_course_summary
WHERE total_courses >= 3
ORDER BY total_courses DESC, full_name;
-- Explanation: The view stores the JOIN and GROUP BY once, so this query is just a
-- filter on a ready-made table. A view is better than copying the same JOIN into
-- every query because: (1) the long query is written in one place, so there is less
-- typing and fewer mistakes; (2) if the logic changes (for example a new column), we
-- change the view once and every query that uses it is fixed; (3) people can query
-- the simple view without needing to understand the underlying JOINs; and (4) the
-- view stores no data of its own, so it always shows the current data.




-- PART 2: A Stored Procedure

DROP PROCEDURE IF EXISTS enroll_student;

DELIMITER //
CREATE PROCEDURE enroll_student(IN p_student_id INT, IN p_course_id INT)
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM Enrolment
    WHERE student_id = p_student_id AND course_id = p_course_id
  ) THEN
    INSERT INTO Enrolment (student_id, course_id) VALUES (p_student_id, p_course_id);
    SELECT 'Enrolment successful' AS message;
  ELSE
    SELECT 'Student is already registered for this course' AS message;
  END IF;
END //
DELIMITER ;
-- Explanation: The procedure takes a student ID and a course ID. IF NOT EXISTS checks
-- whether that pair is already in Enrolment. If not, it inserts the row and reports
-- success; if it is, it inserts nothing and reports that the student is already
-- registered. DELIMITER // makes MySQL treat the whole procedure as one statement,
-- because the semicolons inside it would otherwise end the statement too early.

-- Test it. Ada Obi (matric 20231234) is not enrolled in AIN307, so we use her.
-- IDs are looked up, not typed, because auto-increment numbers may not start at 1.
SET @sid := (SELECT student_id FROM Student WHERE matric_no = '20231234');
SET @cid := (SELECT course_id FROM Course WHERE course_code = 'AIN307');

-- Valid call 
CALL enroll_student(@sid, @cid);
-- Invalid, duplicate call 
CALL enroll_student(@sid, @cid);
-- Explanation: The first call adds Ada to AIN307. The second call finds the same pair
-- already in Enrolment, so the procedure refuses to add it again and says so.


-- PART 3: A Trigger 

DROP TRIGGER IF EXISTS trg_enrolment_capacity;


DELIMITER //
CREATE TRIGGER trg_enrolment_capacity
BEFORE INSERT ON Enrolment
FOR EACH ROW
BEGIN
  DECLARE current_count INT;

  SELECT COUNT(*) INTO current_count
  FROM Enrolment
  WHERE course_id = NEW.course_id
    AND academic_session = NEW.academic_session;

  IF current_count >= 40 THEN
    SIGNAL SQLSTATE '45000'
       SET MESSAGE_TEXT = 'Enrolment rejected: course has reached its maximum capacity of 40 students';
  END IF;
END //
DELIMITER ;
-- Explanation: The trigger runs automatically BEFORE every INSERT on Enrolment. It
-- counts how many students are already in that course for that academic session. If
-- there are already 40 or more, SIGNAL raises our own error (Error 1644), which
-- cancels the INSERT. Because it lives in the table, it protects the rule whoever
-- inserts the row and however they do it 


-- PART 4: Testing the Trigger, then clean up

-- 1. Create 40 temporary test students
SET SESSION cte_max_recursion_depth = 1000;
INSERT INTO Student (matric_no, full_name)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 40)
SELECT CONCAT('CAP', LPAD(n, 4, '0')), CONCAT('Capacity Test ', n) FROM seq;

-- 2. Fill COS301 up to exactly 40 students
SET @course := (SELECT course_id FROM Course WHERE course_code = 'COS301');
SET @needed := 40 - (SELECT COUNT(*) FROM Enrolment WHERE course_id = @course);
SET @sql := CONCAT('INSERT INTO Enrolment (student_id, course_id) ',
                   'SELECT student_id, ', @course, ' FROM Student ',
                   'WHERE matric_no LIKE ''CAP%'' ORDER BY student_id LIMIT ?');
PREPARE fill FROM @sql;
EXECUTE fill USING @needed;
DEALLOCATE PREPARE fill;


SELECT COUNT(*) AS students_in_cos301 FROM Enrolment WHERE course_id = @course;



-- 3. The 41st enrolment must be rejected by the trigger.

SET @cap40 := (SELECT student_id FROM Student WHERE matric_no = 'CAP0040');
CALL enroll_student(@cap40, @course);
-- Explanation: CAP0040 is not yet in COS301, so the procedure tries to insert the row.
-- The trigger counts 40 students already in the course and raises Error 1644


-- 4. Remove the temporary test data
SET SQL_SAFE_UPDATES = 0;
DELETE FROM Enrolment
WHERE student_id IN (SELECT student_id FROM Student WHERE matric_no LIKE 'CAP%');
DELETE FROM Student WHERE matric_no LIKE 'CAP%';
SET SQL_SAFE_UPDATES = 1;


SELECT COUNT(*) AS cap_students_left FROM Student WHERE matric_no LIKE 'CAP%';
SELECT COUNT(*) AS cos301_students FROM Enrolment WHERE course_id = @course;


